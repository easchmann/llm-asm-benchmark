.text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg r at stack+8

bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # s
    movq %r8, %rbx           # q
    movq %r9, %rbp           # p
    movq 56(%rsp), %r11      # r (after 6 pushes, offset = 48+8 = 56)

    # Initialize s[0..m-1] = 0.0
    xorps %xmm0, %xmm0
    movq $0, %rax            # j = 0
.Linit_s:
    cmpq %r12, %rax
    jge .Linit_done
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Linit_s
.Linit_done:

    # Outer loop over rows i = 0 .. n-1
    movq $0, %rcx            # i = 0
.Lrow_loop:
    cmpq %r13, %rcx
    jge .Ldone

    # row pointer = A + i*m*8
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %rsi

    # load r[i] scalar
    movsd (%r11,%rcx,8), %xmm6

    # vector_end = m & ~3
    movq %r12, %r10
    andq $-4, %r10

    # ymm0 = 0 (accumulator for the vector part of dot product)
    vxorpd %ymm0, %ymm0, %ymm0

    # scalar accumulator for remainder
    xorps %xmm7, %xmm7

    movq $0, %rax            # j = 0

    # Vector loop over columns, 4 at a time
.Lvec_loop:
    cmpq %r10, %rax
    jge .Lvec_done

    vmovupd (%rsi,%rax,8), %ymm2      # A[i][j..j+3]
    vmovupd (%rbp,%rax,8), %ymm1      # p[j..j+3]

    vmulpd %ymm2, %ymm1, %ymm1        # A * p
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate q[i]

    # s[j..j+3] += A[i][j..j+3] * r[i]
    vmovupd (%r15,%rax,8), %ymm3      # s
    vbroadcastsd %xmm6, %ymm5         # broadcast r[i]
    vmulpd %ymm2, %ymm5, %ymm4        # A * r[i]
    vaddpd %ymm3, %ymm4, %ymm3        # s update
    vmovupd %ymm3, (%r15,%rax,8)

    addq $4, %rax
    jmp .Lvec_loop
.Lvec_done:

    # Scalar remainder loop
.Lscalar_loop:
    cmpq %r12, %rax
    jge .Ldone_row

    movsd (%rsi,%rax,8), %xmm1        # A[i][j]
    movsd (%rbp,%rax,8), %xmm2        # p[j]
    mulsd %xmm1, %xmm2                # A * p
    addsd %xmm2, %xmm7                # scalar sum for q[i]

    # s[j] += A[i][j] * r[i]
    movsd (%r15,%rax,8), %xmm3
    movsd %xmm6, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r15,%rax,8)

    incq %rax
    jmp .Lscalar_loop
.Ldone_row:

    # Reduce vector sum in ymm0 to scalar, add scalar remainder, store to q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0         # sum of two 128-bit halves
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal sum
    vaddsd %xmm0, %xmm7, %xmm0         # total
    movsd %xmm0, (%rbx,%rcx,8)         # q[i]

    incq %rcx
    jmp .Lrow_loop
.Ldone:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
