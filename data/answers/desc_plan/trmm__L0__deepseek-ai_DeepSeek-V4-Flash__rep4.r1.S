.globl trmm
.text

trmm:
    # Save callee-saved registers.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments into callee-saved registers.
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n

    # Broadcast alpha to ymm1 (4 doubles).
    vbroadcastsd %xmm0, %ymm1

    # Precompute n_vec = n & ~3  and n_tail = n & 3
    movq %r13, %r10
    andq $-4, %r10           # r10 = n_vec
    movq %r13, %r11
    andq $3, %r11            # r11 = n_tail

    # Outer loop over i = 0 .. m-1
    xorq %r8, %r8            # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    # Compute B_row_i = B + i*n*8
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # i*n*8
    leaq (%rcx,%rax), %r14   # r14 = B + i*n*8  (row i of B)

    # Compute A_col_base = A + i*8
    movq %r8, %rax
    shlq $3, %rax            # i*8
    leaq (%rdx,%rax), %r15   # r15 = A + i*8

    # Middle loop over j blocks (vector part)
    xorq %r9, %r9            # j = 0
    cmpq %r10, %r9
    jge .Ltail

.Ljblock:
    # pB_out = B_row_i + j*8
    movq %r9, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %rbx   # rbx = &B[i*n + j]

    # pB_k = B_row_i + n*8 + j*8  = B + (i+1)*n*8 + j*8
    movq %r13, %rax
    shlq $3, %rax            # n*8
    movq %r14, %rdi
    addq %rax, %rdi          # rdi = B + (i+1)*n*8 (base for k loop)
    movq %r9, %rax
    shlq $3, %rax
    addq %rax, %rdi          # rdi = B + (i+1)*n*8 + j*8   (pB_k)

    # Accumulator ymm4 = 0
    vxorps %ymm4, %ymm4, %ymm4

    # k = i+1
    movq %r8, %rax
    incq %rax                # k = i+1
    cmpq %r12, %rax
    jge .Lk_done

    # Save A pointer for inner loop (we'll use %r15 as base and advance)
    # For vector loop, we advance a pointer through A.
    # Use %rbp as A column pointer (callee-saved, but we didn't save it)
    # Instead use %rsi for k counter, %r15 for A pointer advance.
    # Save original A pointer? We already have %rdx for A base.
    # We'll compute A[k*m+i] on the fly from %rdx, m, i.
    # Use %rsi for k, %rdi for pB_k, %rbx for pB_out.
    movq %r8, %rsi
    incq %rsi                # k = i+1

.Lk_loop:
    cmpq %r12, %rsi
    jge .Lk_done

    # Compute address of A[k*m + i] = A + (k*m + i)*8
    movq %rsi, %rax
    imulq %r12, %rax         # k*m
    addq %r8, %rax           # k*m + i
    shlq $3, %rax            # *8
    leaq (%rdx,%rax), %rcx_tmp   # use a temporary register
    # Actually, we can use %r9 for this (since we no longer need j in this loop)
    leaq (%rdx,%rax), %r9    # r9 = address of A[k*m+i]

    # Load scalar a from r9, broadcast to ymm3
    vmovsd (%r9), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load 4 doubles from pB_k (rdi)
    vmovupd (%rdi), %ymm2

    # FMA: ymm4 += a * b
    vfmadd231pd %ymm2, %ymm3, %ymm4

    # Increment pB_k by n*8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %rdi

    # Increment k
    incq %rsi
    jmp .Lk_loop

.Lk_done:
    # Multiply accumulator by alpha
    vmulpd %ymm1, %ymm4, %ymm4

    # Store to pB_out (rbx)
    vmovupd %ymm4, (%rbx)

    # Next j block: j += 4
    addq $4, %r9
    cmpq %r10, %r9
    jl .Ljblock

.Ltail:
    # Handle tail (1..3 columns) scalar
    cmpq $0, %r11
    je .Lnext_i

    # For t = 0; t < n_tail; t++:
    xorq %r9, %r9           # t = 0
.Ltail_loop:
    cmpq %r11, %r9
    jge .Lnext_i

    # Compute j = n_vec + t = r10 + r9
    movq %r10, %rax
    addq %r9, %rax           # j = n_vec + t

    # Original B[i*n+j] address = B_row_i + j*8
    movq %rax, %rbx
    shlq $3, %rbx
    leaq (%r14,%rbx), %rbx   # rbx = &B[i*n + j]

    # Load original value into xmm2
    vmovsd (%rbx), %xmm2

    # sum = 0.0 in xmm5
    vxorps %xmm5, %xmm5, %xmm5

    # k = i+1
    movq %r8, %rsi
    incq %rsi

.Ltail_k_loop:
    cmpq %r12, %rsi
    jge .Ltail_k_done

    # Compute A[k*m+i] address
    movq %rsi, %rax
    imulq %r12, %rax        # k*m
    addq %r8, %rax          # k*m + i
    shlq $3, %rax
    leaq (%rdx,%rax), %rcx   # rcx = address of A[k*m+i]
    vmovsd (%rcx), %xmm3    # a

    # Compute B[k*n+j] address = B + (k*n + j)*8
    movq %rsi, %rax
    imulq %r13, %rax        # k*n
    movq %r10, %rdi         # n_vec
    addq %r9, %rdi          # j = n_vec + t
    addq %rdi, %rax         # k*n + j
    shlq $3, %rax
    leaq (%rcx,%rax), %rdi   # rdi = &B[k*n+j]

    vmovsd (%rdi), %xmm4    # b
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5   # sum += a*b

    incq %rsi
    jmp .Ltail_k_loop

.Ltail_k_done:
    # B[i*n+j] = alpha * (original + sum)
    vaddsd %xmm2, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%rbx)

    incq %r9
    jmp .Ltail_loop

.Lnext_i:
    # Next i
    incq %r8
    jmp .Li_loop

.Ldone:
    # Restore callee-saved registers.
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
