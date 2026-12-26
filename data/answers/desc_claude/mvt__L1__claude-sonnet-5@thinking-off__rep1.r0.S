# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# for i in 0..n-1: x1[i] += sum_j A[i*n+j] * y_1[j]
# for i in 0..n-1: x2[i] += sum_j A[j*n+i] * y_2[j]

.globl mvt
.text
.align 16
mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    testq %rdi, %rdi
    jle .Ldone

    movq %rdi, %rbp      # n
    movq %rsi, %r10      # x1
    movq %rdx, %r11      # x2
    movq %rcx, %r12      # y_1
    movq %r8,  %r13      # y_2
    movq %r9,  %r14      # A

    # --- first loop: x1[i] += sum_j A[i*n+j]*y_1[j] ---
    xorq %r15, %r15       # i = 0
.Lrow_loop:
    cmpq %rbp, %r15
    jge .Lcol_loop_init

    movq %r15, %rax
    imulq %rbp, %rax      # i*n
    leaq (%r14,%rax,8), %rbx  # A + i*n (pointer to row i)

    xorpd %xmm0, %xmm0     # scalar accumulator (unused if vector path taken)
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator

    xorq %rcx, %rcx        # j = 0
    movq %rbp, %rdx
    andq $-4, %rdx          # n rounded down to multiple of 4

.Lrow_vec:
    cmpq %rdx, %rcx
    jge .Lrow_tail
    vmovupd (%rbx,%rcx,8), %ymm2
    vmovupd (%r12,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rcx
    jmp .Lrow_vec

.Lrow_tail:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovapd %xmm1, %xmm0

.Lrow_scalar:
    cmpq %rbp, %rcx
    jge .Lrow_store
    movsd (%rbx,%rcx,8), %xmm2
    movsd (%r12,%rcx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    jmp .Lrow_scalar

.Lrow_store:
    movsd (%r10,%r15,8), %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, (%r10,%r15,8)

    incq %r15
    jmp .Lrow_loop

.Lcol_loop_init:
    # --- second loop: x2[i] += sum_j A[j*n+i]*y_2[j] ---
    xorq %r15, %r15       # i = 0
.Lcol_loop:
    cmpq %rbp, %r15
    jge .Ldone

    xorpd %xmm0, %xmm0     # accumulator
    xorq %rcx, %rcx        # j = 0

.Lcol_scalar:
    cmpq %rbp, %rcx
    jge .Lcol_store
    movq %rcx, %rax
    imulq %rbp, %rax       # j*n
    addq %r15, %rax        # j*n + i
    movsd (%r14,%rax,8), %xmm2
    movsd (%r13,%rcx,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    jmp .Lcol_scalar

.Lcol_store:
    movsd (%r11,%r15,8), %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, (%r11,%r15,8)

    incq %r15
    jmp .Lcol_loop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
