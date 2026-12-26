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

    # Quick vectors for loop constants.
    movq %r13, %rax
    shlq $3, %rax            # n * 8   (bytes per row of B)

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

    # Compute A_col = A + i*8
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

    # pB_k = B + (i+1)*n*8 + j*8  = B_row_i + n*8 + j*8
    movq %r13, %rax
    shlq $3, %rax            # n*8
    leaq (%r14,%rax), %r9_tmp?   # but we already use r9 for j, use another temp
    # Actually, we need a temporary for pB_k. Let's use %rax for that.
    movq %rax, %r11_tmp?     # we'll set this properly later.

    # Instead compute pB_k = B_row_i + n*8 + j*8
    movq %r13, %rax
    shlq $3, %rax            # n*8
    leaq (%r14,%rax), %rdi   # rdi = B + (i+1)*n*8 (base for k loop)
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

.Lk_loop:
    # Load a = A[k*m + i] from r15 (which points to A + i*8)
    # r15 currently points to A + i*8 + (k - (i+1))*m*8? We'll adjust.
    # Actually, we need to advance r15 per k. We'll use a copy.
    # But r15 is also needed for the tail. We'll use another register.
    # Let's use %r9 for pointer to A column element.
    # For simplicity, we'll compute address each time (not too costly).
    # We'll use %r9 as a pointer to A column element, but r9 is j counter.
    # We'll store j in another register (like %r9 is fine for now),
    # but we need multiple registers. Let's plan:
    # r8 = i, r9 = j, r10 = n_vec, r11 = n_tail.
    # We also have rbx = pB_out, rdi = pB_k, rsi = k counter, rdx = A pointer,
    # rcx = B pointer, r12=m, r13=n.

    # For A element: we can keep pointer in a free register. Let's use %rax.
    # Compute A[k*m + i] = *(A + (k*m + i)*8) = *(A + i*8 + k*m*8)
    # We know r15 = A + i*8, so we need to advance it by k*m*8.
    # But k changes; we can maintain a pointer.
    # For this implementation, we'll keep a dedicated pointer in a register.
    # We'll use %r9 as pointer to A column element. But we already use r9 for j.
    # To avoid complex addressing, we'll compute on the fly:

    # k is in %rax (but we need it for loop counter). Let's use %rsi for k.
    movq %r8, %rsi
    incq %rsi                # k = i+1

.Lk_loop_start:
    cmpq %r12, %rsi
    jge .Lk_done

    # Compute address of A[k*m + i] = A + (k*m + i)*8 = A + i*8 + k*m*8
    # We have m in r12, i in r8, k in rsi.
    movq %rsi, %rax
    imulq %r12, %rax         # k*m
    addq %r8, %rax           # k*m + i
    shlq $3, %rax
    leaq (%rdx,%rax), %r9    # r9 = address of A[k*m + i]

    # Load scalar a from r9, broadcast to ymm3
    vmovsd (%r9), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Load 4 doubles from pB_k (rsi? No, pB_k in rdi)
    vmovupd (%rdi), %ymm2

    # FMA: ymm4 += a * b
    vfmadd231pd %ymm2, %ymm3, %ymm4

    # Increment pB_k by n*8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %rdi

    # Increment k
    incq %rsi
    jmp .Lk_loop_start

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
    leaq (%rdx,%rax), %r9   # r9 = address of A[k*m+i]
    vmovsd (%r9), %xmm3    # a

    # Compute B[k*n+j] address = B + k*n*8 + j*8
    movq %rsi, %rax
    imulq %r13, %rax        # k*n
    addq %rax, %rax?        # wait we need k*n*8
    shlq $3, %rax           # k*n*8
    movq %r10, %rcx_tmp?    # Let's use %r15 for j? We'll just compute directly.

    # Because we have r10=n_vec, r9=j (but r9 used for A). We'll use another reg.
    # Actually we used r9 for A address; we need j saved. Save j in rdi? we have rdi = pB_k already?? no.
    # Let's recompute using r10 and r9 carefully.
    # r10 = n_vec, r9 = t (or j adjusted). We need j = r10 + r9.
    # We'll save j in r11? but r11 is n_tail. Let's use a stack? No.
    # Better: compute B address using pointer arithmetic from the known B pointer.
    # We have rcx = B, r13 = n, rsi = k, and j = r10 + r9.
    # Compute (k*n + j)*8.
    movq %rsi, %rax
    imulq %r13, %rax        # k*n
    movq %r10, %rdi         # n_vec
    addq %r9, %rdi          # j = n_vec + t
    addq %rdi, %rax         # k*n + j
    shlq $3, %rax           # byte offset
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
