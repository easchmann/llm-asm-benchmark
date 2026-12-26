# void jacobi2d(long tsteps, long n, double *A, double *B)
# AT&T syntax, x86-64 System V, AVX
#
# Each interior element is computed as
#   0.2 * (c + left + right + down + up)
# with the additions done in that order. Vectorisation is across j only,
# so each element keeps the same per-element operation order.

        .section .rodata
        .align 8
.Lc02:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = {0.2,0.2,0.2,0.2}

        leaq    (,%rsi,8), %r11         # r11 = row stride in bytes
        movq    %rdx, %r8               # r8  = src (A first)
        movq    %rcx, %r9               # r9  = dst (B first)
        leaq    (%rdi,%rdi), %r10       # r10 = 2*tsteps half-steps
        leaq    -1(%rsi), %r12          # r12 = n-1 (exclusive upper bound)

.Lhalf:
        movq    $1, %rbx                # i = 1
        leaq    (%r8,%r11), %r13        # r13 = &src[1][0]
        leaq    (%r9,%r11), %r14        # r14 = &dst[1][0]

.Lrow:
        leaq    (%r13,%r11), %r15       # r15 = &src[i+1][0]
        movq    %r13, %rcx
        subq    %r11, %rcx              # rcx = &src[i-1][0]
        movq    $1, %rax                # j = 1

.Lvec:
        leaq    4(%rax), %rdi
        cmpq    %r12, %rdi              # need j+4 <= n-1
        ja      .Lscalar
        vmovupd (%r13,%rax,8), %ymm0            # center
        vaddpd  -8(%r13,%rax,8), %ymm0, %ymm0   # + left
        vaddpd  8(%r13,%rax,8), %ymm0, %ymm0    # + right
        vaddpd  (%r15,%rax,8), %ymm0, %ymm0     # + down (i+1)
        vaddpd  (%rcx,%rax,8), %ymm0, %ymm0     # + up (i-1)
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

.Lscalar:
        cmpq    %r12, %rax
        jae     .Lrowdone
        vmovsd  (%r13,%rax,8), %xmm0
        vaddsd  -8(%r13,%rax,8), %xmm0, %xmm0
        vaddsd  8(%r13,%rax,8), %xmm0, %xmm0
        vaddsd  (%r15,%rax,8), %xmm0, %xmm0
        vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rax,8)
        incq    %rax
        jmp     .Lscalar

.Lrowdone:
        addq    %r11, %r13
        addq    %r11, %r14
        incq    %rbx
        cmpq    %r12, %rbx              # i < n-1
        jb      .Lrow

        xchgq   %r8, %r9                # swap src/dst
        decq    %r10
        jnz     .Lhalf

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
