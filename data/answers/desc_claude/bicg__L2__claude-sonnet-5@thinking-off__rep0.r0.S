# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
#
# s = A^T * r   (length m)
# q = A * p     (length n)
#
# Args (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   r9 is used but we need a 7th arg "r" which is on the stack at [rsp+8] (after return addr),
#   since only 6 integer args fit in registers.
#
# Strategy:
#  1. Zero s[0..m-1].
#  2. For each row i in [0, n):
#       rv = r[i]
#       acc = 0
#       for j in [0, m):
#           a = A[i*m+j]
#           s[j] += a * rv
#           acc += a * p[j]
#       q[i] = acc
#
# This computes both s = A^T r and q = A p in one pass over A, row by row.

.globl bicg
.text
.p2align 4
bicg:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Load 7th argument "r" from stack (after 6 pushes + original return addr)
    # Stack layout at this point: [rsp+0]=rbp saved ... need offset to original r arg.
    # After 6 pushes (48 bytes) + return address (8 bytes) = 56 bytes offset to 7th stack arg.
    movq    56(%rsp), %r11        # r11 = r pointer

    movq    %rdi, %r12            # r12 = m
    movq    %rsi, %r13            # r13 = n
    movq    %rdx, %r14            # r14 = A
    movq    %rcx, %r15            # r15 = s
    movq    %r8,  %rbp            # rbp = q
    movq    %r9,  %rbx            # rbx = p
    # r11 = r (already set)

    testq   %r12, %r12
    jle     .Ldone
    testq   %r13, %r13
    jle     .Ldone

    # Zero s[0..m-1]
    xorq    %rax, %rax
.Lzero_loop:
    cmpq    %r12, %rax
    jge     .Lzero_done
    movq    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    xorq    %r10, %r10            # r10 = i (row index)
.Lrow_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    # rv = r[i]
    movsd   (%r11,%r10,8), %xmm0

    # row base pointer in A
    movq    %r10, %rax
    imulq   %r12, %rax            # rax = i*m
    leaq    (%r14,%rax,8), %r9    # r9 = &A[i*m]

    vxorpd  %xmm1, %xmm1, %xmm1   # acc (scalar accumulator) for q[i]

    xorq    %rax, %rax            # j = 0

    # vector accumulator for acc, using 4 doubles (AVX)
    vxorpd  %ymm2, %ymm2, %ymm2

    movq    %r12, %rcx
    andq    $-4, %rcx             # rcx = m rounded down to multiple of 4

.Lcol_vec:
    cmpq    %rcx, %rax
    jge     .Lcol_tail

    vmovupd (%r9,%rax,8), %ymm3        # a = A[i*m+j .. j+3]

    # s[j..j+3] += a * rv
    vbroadcastsd %xmm0, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5        # ymm5 = a * rv
    vmovupd (%r15,%rax,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%r15,%rax,8)

    # acc += a * p[j..j+3]
    vmovupd (%rbx,%rax,8), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm2, %ymm7, %ymm2

    addq    $4, %rax
    jmp     .Lcol_vec

.Lcol_tail:
    # horizontal sum of ymm2 into xmm1
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

.Lcol_scalar:
    cmpq    %r12, %rax
    jge     .Lrow_end

    movsd   (%r9,%rax,8), %xmm3        # a
    mulsd   %xmm0, %xmm3               # a * rv -> but need separate copy
    # recompute a separately for p multiplication
    movsd   (%r9,%rax,8), %xmm4        # a (fresh)

    movsd   (%r15,%rax,8), %xmm5       # s[j]
    addsd   %xmm3, %xmm5
    movsd   %xmm5, (%r15,%rax,8)

    movsd   (%rbx,%rax,8), %xmm6       # p[j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm1

    incq    %rax
    jmp     .Lcol_scalar

.Lrow_end:
    movsd   %xmm1, (%rbp,%r10,8)       # q[i] = acc

    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
