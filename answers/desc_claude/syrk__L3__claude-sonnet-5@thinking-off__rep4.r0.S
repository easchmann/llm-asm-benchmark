# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV x86-64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# C is n x n, row-major, stride n.
# A is n x m, row-major, stride m.
#
# For i in [0,n), for j in [0,i] (lower triangle incl diagonal):
#   C[i*n+j] = alpha * dot(A[i,:], A[j,:]) + beta * C[i*n+j]

    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r8        # n
    movq %rsi, %r9         # m
    movq %rdx, %r10        # C
    movq %rcx, %r11         # A

    movsd %xmm0, %xmm8     # alpha
    movsd %xmm1, %xmm9     # beta

    testq %r8, %r8
    jle .Ldone

    xorq %r12, %r12        # i = 0

.Louter_i:
    cmpq %r8, %r12
    jge .Ldone

    movq %r12, %rax
    imulq %r9, %rax
    leaq (%r11, %rax, 8), %r13   # r13 = &A[i,0]

    movq %r12, %rax
    imulq %r8, %rax
    leaq (%r10, %rax, 8), %r14   # r14 = &C[i,0]

    xorq %r15, %r15        # j = 0

.Linner_j:
    cmpq %r12, %r15
    jg .Lnext_i

    movq %r15, %rax
    imulq %r9, %rax
    leaq (%r11, %rax, 8), %rbx   # rbx = &A[j,0]

    xorq %rcx, %rcx         # k = 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator vector (4 doubles)

    movq %r9, %rbp           # m
    movq %rbp, %rax
    andq $-4, %rax            # largest multiple of 4 <= m

.Ldot_vec_loop:
    cmpq %rax, %rcx
    jge .Ldot_vec_done
    vmovupd (%r13, %rcx, 8), %ymm1
    vmovupd (%rbx, %rcx, 8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $4, %rcx
    jmp .Ldot_vec_loop

.Ldot_vec_done:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 low = sum of 4 lanes

.Ldot_tail_loop:
    cmpq %rbp, %rcx
    jge .Ldot_done
    movsd (%r13, %rcx, 8), %xmm5
    movsd (%rbx, %rcx, 8), %xmm6
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm0
    incq %rcx
    jmp .Ldot_tail_loop

.Ldot_done:
    mulsd %xmm8, %xmm0        # alpha * dot

    movsd (%r14, %r15, 8), %xmm1
    mulsd %xmm9, %xmm1        # beta * C[i,j]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %r15, 8)

    incq %r15
    jmp .Linner_j

.Lnext_i:
    incq %r12
    jmp .Louter_i

.Ldone:
    vzeroupper
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
