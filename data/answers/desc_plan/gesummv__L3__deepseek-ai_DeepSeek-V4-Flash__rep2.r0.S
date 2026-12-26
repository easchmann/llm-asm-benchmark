.globl gesummv
.text

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rsi = A
# rdx = B
# rcx = tmp
# r8  = x
# r9  = y

gesummv:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move n into a callee-saved register
    movq %rdi, %rbx          # rbx = n (rows, also columns)

    # Move pointers to callee-saved registers
    movq %rsi, %r12          # r12 = A
    movq %rdx, %r13          # r13 = B
    movq %rcx, %r14          # r14 = tmp
    movq %r8,  %r15          # r15 = x

    # Keep alpha and beta in xmm8, xmm9 (caller-saved, but we control them)
    vmovapd %xmm0, %xmm8     # xmm8 = alpha
    vmovapd %xmm1, %xmm9     # xmm9 = beta

    # ---------------------------------------------
    # 1) First pass: compute tmp[i] = A[i] · x
    # ---------------------------------------------
    xorq %r10, %r10          # r10 = i = 0
.L_row_loop_A:
    cmpq %rbx, %r10
    jge .L_done_A

    # Compute base pointer for A row i: A + i*n*8
    movq %r10, %rax
    imulq %rbx, %rax         # rax = i*n
    shlq $3, %rax            # rax = i*n*8
    leaq (%r12,%rax), %r11   # r11 = &A[i][0]

    # Initialize scalar accumulator in xmm7 = 0.0
    vxorpd %xmm7, %xmm7, %xmm7

    # j = 0
    xorq %rcx, %rcx          # rcx = j

    # Vector loop while (j+3 < n)
.L_A_vec_loop:
    leaq 3(%rcx), %rax
    cmpq %rbx, %rax
    jge .L_A_remainder

    # Load 4 elements from A row and x
    vmovupd (%r11,%rcx,8), %ymm0   # ymm0 = A[i][j..j+3]
    vmovupd (%r15,%rcx,8), %ymm1   # ymm1 = x[j..j+3]
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm2, %ymm7, %ymm7     # accumulate in ymm7

    addq $4, %rcx
    jmp .L_A_vec_loop

.L_A_remainder:
    # Horizontal sum of ymm7 -> xmm7 scalar
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7   # now xmm7[0] = sum

    # Scalar remainder loop while j < n
.L_A_scalar_loop:
    cmpq %rbx, %rcx
    jge .L_A_store

    movsd (%r11,%rcx,8), %xmm0
    movsd (%r15,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm7

    incq %rcx
    jmp .L_A_scalar_loop

.L_A_store:
    # tmp[i] = xmm7[0]
    movq %r14, %rax
    movq %r10, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd %xmm7, (%rax)

    incq %r10
    jmp .L_row_loop_A

.L_done_A:

    # ---------------------------------------------
    # 2) Second pass: compute y[i] = alpha*tmp[i] + beta*(B[i]·x)
    # ---------------------------------------------
    xorq %r10, %r10          # i = 0
.L_row_loop_B:
    cmpq %rbx, %r10
    jge .L_done_B

    # Compute pointer to B row i: B + i*n*8
    movq %r10, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r13,%rax), %r11   # r11 = &B[i][0]

    # Initialize scalar accumulator for B dot x
    vxorpd %xmm7, %xmm7, %xmm7

    xorq %rcx, %rcx          # j = 0

    # Vector loop for B row
.L_B_vec_loop:
    leaq 3(%rcx), %rax
    cmpq %rbx, %rax
    jge .L_B_remainder

    vmovupd (%r11,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm2, %ymm7, %ymm7

    addq $4, %rcx
    jmp .L_B_vec_loop

.L_B_remainder:
    # Horizontal sum
    vextractf128 $1, %ymm7, %xmm0
    vaddpd %xmm0, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7

    # Scalar remainder for B
.L_B_scalar_loop:
    cmpq %rbx, %rcx
    jge .L_B_combine

    movsd (%r11,%rcx,8), %xmm0
    movsd (%r15,%rcx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm7

    incq %rcx
    jmp .L_B_scalar_loop

.L_B_combine:
    # y[i] = alpha * tmp[i] + beta * (B·x)
    # load tmp[i]
    movq %r14, %rax
    movq %r10, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0     # xmm0 = tmp[i]

    mulsd %xmm8, %xmm0      # xmm0 = alpha * tmp[i]
    mulsd %xmm9, %xmm7      # xmm7 = beta * (B·x)
    addsd %xmm7, %xmm0      # xmm0 = final y[i]

    # store to y[i]
    movq %r9, %rax
    movq %r10, %rdx
    imulq $8, %rdx
    addq %rdx, %rax
    movsd %xmm0, (%rax)

    incq %r10
    jmp .L_row_loop_B

.L_done_B:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
