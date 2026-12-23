    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Load parameters into callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8, %rbx           # q
    movq    %r9, %rax           # p
    movq    16(%rbp), %rdx      # r (argument at 8(%rsp)+8 = 16(%rbp))

    # Initialize s[0..m-1] = 0.0
    xorl    %ecx, %ecx
    xorps   %xmm0, %xmm0
.Linit_s:
    cmpq    %r12, %rcx
    jge     .Linit_s_done
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    jmp     .Linit_s
.Linit_s_done:

    # Outer loop over i = 0 .. n-1
    xorl    %r10d, %r10d        # i = 0
.Louter_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    # Compute row pointer: A_row = A + i * m
    movq    %r10, %r11
    imulq   %r12, %r11
    leaq    (%r14,%r11,8), %r11   # r11 = &A[i*m]

    # Initialize q[i] = 0.0 (using scalar accumulator)
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%r10,8)   # q[i] = 0.0

    # Load r[i]
    movsd   (%rdx,%r10,8), %xmm1   # r[i]
    vbroadcastsd %xmm1, %ymm1      # ymm1 = [r[i], r[i], r[i], r[i]]

    # Inner loop: vector part (4 doubles at a time)
    xorl    %ecx, %ecx            # j = 0
    movq    %r12, %r8
    andq    $-4, %r8              # m4 = m & ~3

    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0 for q accumulator (vector)

.Linner_vec:
    cmpq    %r8, %rcx
    jge     .Linner_scalar

    # Load A[i*m + j .. j+3] into ymm2
    vmovupd (%r11,%rcx,8), %ymm2

    # Update s: s[j..j+3] += r[i] * A[i*m+j..j+3]
    vmovupd (%r15,%rcx,8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r15,%rcx,8)

    # Compute q accumulation: q[i] += sum(A[i*m+j..j+3] * p[j..j+3])
    vmovupd (%rax,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0   # accumulate in ymm0

    addq    $4, %rcx
    jmp     .Linner_vec

.Linner_scalar:
    cmpq    %r12, %rcx
    jge     .Linner_done

    movsd   (%r11,%rcx,8), %xmm2   # A[i*m+j]
    movsd   (%rax,%rcx,8), %xmm3   # p[j]

    # s[j] += r[i] * A[i*m+j]
    movsd   (%r15,%rcx,8), %xmm4
    movsd   %xmm1, %xmm5           # copy r[i]
    mulsd   %xmm2, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15,%rcx,8)

    # q[i] += A[i*m+j] * p[j]  (scalar part)
    mulsd   %xmm3, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0   # add to the scalar q accumulator (xmm0 lower)

    incq    %rcx
    jmp     .Linner_scalar

.Linner_done:
    # Reduce ymm0 (vector accumulator) and add to xmm0 (scalar accumulator)
    # First sum all 4 doubles in ymm0, then add to scalar
    vhaddpd %ymm0, %ymm0, %ymm0    # [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $1, %ymm0, %ymm0, %ymm6  # [a2+a3, a0+a1, a2+a3, a0+a1]
    vaddpd  %ymm6, %ymm0, %ymm0    # [sum, sum, sum, sum]
    vmovsd  %xmm0, %xmm7           # xmm7 = vector sum (lower 64 bits)
    vaddsd  %xmm7, %xmm0, %xmm0    # add scalar part from xmm0 to vector sum
    movsd   %xmm0, (%rbx,%r10,8)   # store final q[i]

    incq    %r10
    jmp     .Louter_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size bicg, .-bicg
