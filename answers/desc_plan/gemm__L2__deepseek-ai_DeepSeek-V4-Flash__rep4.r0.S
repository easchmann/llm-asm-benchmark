.text
.globl gemm

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save constants
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # save C pointer (for later use)
    movq %r8, %r14         # r14 = A base
    movq %r9, %r15         # r15 = B base

    # Save alpha and beta in xmm6, xmm7 (callee-saved)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # Loop over rows i
    xorq %rbx, %rbx        # i = 0
.Li_loop:
    cmpq %r10, %rbx
    jge .Ldone

    # Compute C_row_i = C + i*nj*8
    movq %r13, %rax
    movq %rbx, %rcx
    imulq %r11, %rcx       # i*nj
    leaq (%rax,%rcx,8), %rdi   # C_row_i

    # Compute A_row_i = A + i*nk*8
    movq %r14, %rax
    movq %rbx, %rcx
    imulq %r12, %rcx       # i*nk
    leaq (%rax,%rcx,8), %r8    # A_row_i

    # j loop
    xorq %r12, %r12        # j = 0
.Lj_loop:
    cmpq %r11, %r12
    jge .Lnext_i

    # Check if at least 4 columns left
    movq %r11, %rax
    subq %r12, %rax
    cmpq $4, %rax
    jl .Lscalar_tail

    # Vectorized 4-wide compute
    # acc = ymm0 = 0.0
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorq %r9, %r9          # k = 0
    movq %r8, %rsi         # A_ptr = A_row_i
    # B_ptr = B + k*nj*8 + j*8, start at k=0:
    movq %r15, %rax        # B base
    imulq %r11, %r9        # k*nj (k=0 -> 0)
    addq %r12, %r9         # + j
    leaq (%rax,%r9,8), %rdx # B_ptr

.Lk_vector:
    cmpq %r12, %r10        # k < nk
    # Note: need nk in a register we can compare. We have r12 used for j. Fix:
    # Use r13 as nk instead. We'll adjust below.
    # We'll replace this with correct code later.

    # Actually, let's fix the loop logic properly.
    # We'll use r13 for nk (saved earlier). r12 for j, rbx for i, r10 for ni.
    # Reset k counter to 0:
    xorq %r9, %r9

.Lk_vec:
    cmpq %r13, %r9
    jge .Lend_k_vec

    # Broadcast A[i][k]
    vbroadcastsd (%rsi), %ymm1
    # Load B[k][j..j+3]
    vmovupd (%rdx), %ymm2
    # Multiply and add
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance pointers
    addq $8, %rsi          # A_ptr += 1 double
    addq %r11, %rdx        # B_ptr += nj doubles (row stride)
    incq %r9
    jmp .Lk_vec

.Lend_k_vec:
    # Apply alpha and beta to C[i][j..j+3]
    # load C values
    vmovupd (%rdi), %ymm4   # C[i][j..j+3]
    # tmp = alpha * acc + beta * C
    vmovapd %ymm0, %ymm5
    vmulpd %ymm6, %ymm5, %ymm5   # alpha * acc
    vmulpd %ymm7, %ymm4, %ymm4   # beta * C
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)        # store back

    # Update j pointer (j += 4)
    addq $32, %rdi         # C_row_i += 4 doubles
    addq $4, %r12
    jmp .Lj_loop

.Lscalar_tail:
    # Handle remaining columns (tail < 4)
    movq %r12, %rcx        # j start
.Lscalar_j:
    cmpq %r11, %rcx
    jge .Lnext_i

    # compute scalar sum
    xorpd %xmm0, %xmm0     # sum = 0.0
    xorq %r9, %r9          # k = 0
    movq %r8, %rsi         # A_ptr = A_row_i
    # compute B_ptr = B + k*nj*8 + j*8 for k=0
    movq %r15, %rax
    imulq %r11, %r9
    addq %rcx, %r9
    leaq (%rax,%r9,8), %rdx

.Lk_scalar:
    cmpq %r13, %r9
    jge .Lend_scalar_k
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq %r11, %rdx
    incq %r9
    jmp .Lk_scalar

.Lend_scalar_k:
    # C[i][j] = alpha*sum + beta*C[i][j]
    movsd (%rdi), %xmm1    # C[i][j]
    mulsd %xmm7, %xmm1     # beta * C
    mulsd %xmm6, %xmm0     # alpha * sum
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)

    # move to next j
    addq $8, %rdi
    incq %rcx
    jmp .Lscalar_j

.Lnext_i:
    incq %rbx
    jmp .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
