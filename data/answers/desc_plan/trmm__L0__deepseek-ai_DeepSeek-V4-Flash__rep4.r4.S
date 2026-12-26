.globl trmm
.text

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n

    # Broadcast alpha to ymm1
    vbroadcastsd %xmm0, %ymm1

    # Compute n_vec = n & ~3 and n_tail = n & 3
    movq %r13, %r10
    andq $-4, %r10           # r10 = n_vec (multiple of 4)
    movq %r13, %r11
    andq $3, %r11            # r11 = n_tail (0-3)

    # Outer loop over i = 0 .. m-1
    xorq %r8, %r8            # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    # Compute B_row_i = B + i*n*8
    movq %r8, %rax
    imulq %r13, %rax         # i*n
    shlq $3, %rax            # i*n*8
    addq %rcx, %rax          # B + i*n*8
    movq %rax, %r14          # r14 = pointer to row i of B

    # Compute A_col_base = A + i*8
    movq %r8, %rax
    shlq $3, %rax            # i*8
    addq %rdx, %rax          # A + i*8
    movq %rax, %r15          # r15 = pointer to column i of A (will increment)

    # Vector part: process j in blocks of 4
    xorq %r9, %r9            # j = 0
    cmpq %r10, %r9
    jge .Ltail

.Ljblock:
    # For this jblock, save pointers
    # r14 = B_row_i (used for storing results)
    # r15 = A_col_base (used for loading A values)

    # pB_out = r14 + j*8
    movq %r9, %rax
    shlq $3, %rax
    leaq (%r14,%rax), %rbx   # rbx = &B[i*n + j]

    # pB_k_start = B + (i+1)*n*8 + j*8
    # This is B_row_i + n*8 + j*8
    movq %r14, %rax
    addq %r13, %rax          # + n*8
    shlq $3, %rax            # oops, need to add n*8
    # Let me recompute properly:
    movq %r14, %rax
    movq %r13, %rdi
    shlq $3, %rdi            # n*8
    addq %rdi, %rax          # B_row_i + n*8 = B + (i+1)*n*8
    movq %r9, %rdi
    shlq $3, %rdi            # j*8
    addq %rdi, %rax          # B + (i+1)*n*8 + j*8
    movq %rax, %rsi          # rsi = pB_k (will increment in k loop)

    # Accumulator ymm4 = 0
    vxorps %ymm4, %ymm4, %ymm4

    # k = i+1
    movq %r8, %rax
    incq %rax                # rax = i+1 (k counter)

    # A_ptr = r15 (A + i*8), will increment by m*8 each k
    movq %r15, %rdi          # rdi = A_ptr

.Lk_loop:
    cmpq %r12, %rax
    jge .Lk_done

    # Load scalar a = A[k*m + i] from (rdi)
    vmovsd (%rdi), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load 4 doubles from B[k*n + jblock..jblock+3] = (rsi)
    vmovupd (%rsi), %ymm2

    # FMA: ymm4 += a * b
    vfmadd231pd %ymm2, %ymm3, %ymm4

    # Advance rsi by n*8 (next row of B)
    movq %r13, %rdx
    shlq $3, %rdx
    addq %rdx, %rsi

    # Advance rdi by m*8 (next row of A)
    movq %r12, %rdx
    shlq $3, %rdx
    addq %rdx, %rdi

    # Next k
    incq %rax
    jmp .Lk_loop

.Lk_done:
    # Multiply accumulator by alpha
    vmulpd %ymm1, %ymm4, %ymm4

    # Store result to &B[i*n + j]
    vmovupd %ymm4, (%rbx)

    # Next j block
    addq $4, %r9
    cmpq %r10, %r9
    jl .Ljblock

.Ltail:
    # Handle tail (1-3 columns) scalar
    cmpq $0, %r11
    je .Lnext_i

    # For t = 0; t < n_tail; t++
    xorq %r9, %r9           # t = 0 (reuse r9)
.Ltail_loop:
    cmpq %r11, %r9
    jge .Lnext_i

    # j = n_vec + t
    movq %r10, %rax
    addq %r9, %rax           # j = n_vec + t

    # Compute &B[i*n + j]
    movq %r8, %rdi
    imulq %r13, %rdi         # i*n
    addq %rax, %rdi          # i*n + j
    shlq $3, %rdi
    addq %rcx, %rdi          # &B[i*n + j]
    movq %rdi, %rbx          # save pointer to original B value

    # Load original B[i*n+j]
    vmovsd (%rbx), %xmm2

    # sum = 0.0
    vxorps %xmm5, %xmm5, %xmm5

    # k = i+1
    movq %r8, %rsi
    incq %rsi

.Ltail_k_loop:
    cmpq %r12, %rsi
    jge .Ltail_k_done

    # Compute A[k*m + i]
    movq %rsi, %rax
    imulq %r12, %rax        # k*m
    addq %r8, %rax          # k*m + i
    shlq $3, %rax
    addq %rdx, %rax          # &A[k*m + i]
    vmovsd (%rax), %xmm3    # a

    # Compute B[k*n + j]
    movq %rsi, %rax
    imulq %r13, %rax        # k*n
    movq %r10, %rdi
    addq %r9, %rdi          # j = n_vec + t
    addq %rdi, %rax         # k*n + j
    shlq $3, %rax
    addq %rcx, %rax          # &B[k*n + j]
    vmovsd (%rax), %xmm4    # b

    # sum += a * b
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5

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
    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
