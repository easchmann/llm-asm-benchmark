        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

        .section .rodata
        .align 32
.LC0:
        .double 0.2, 0.2, 0.2, 0.2   # four copies for AVX

        .text

// void jacobi2d(long tsteps, long n, double *A, double *B)
// System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        // r12 = n
        movq    %rsi, %r12
        // r13 = n - 2  (loop bound for interior rows/cols)
        movq    %rsi, %r13
        subq    $2, %r13

        // total half-steps = 2 * tsteps
        leaq    (%rdi,%rdi), %rdi

        // ymm15 = 0.2 broadcast
        vmovupd .LC0(%rip), %ymm15

        // rdx = source base, rcx = dest base
        // We'll swap after each half-step

        // outer loop: repeat 2*tsteps times
.Lhalfstep:
        // initialise for row i = 1
        movq    $1, %r8

        // source row 1 = src + n*8
        leaq    (%rdx,%r12,8), %r10
        // source row 0 = src
        movq    %rdx, %rbx
        // source row 2 = src + 2*n*8
        movq    %rdx, %r14
        addq    %r12, %r14
        addq    %r12, %r14
        leaq    (%rdx,%r12,8), %r14   // this is wrong; fix below
        // recompute properly:
        // r14 = src + 2*n*8
        movq    %rdx, %r14
        movq    %r12, %rax
        shlq    $4, %rax              // 16*n = 2*n*8
        addq    %rax, %r14

        // dest row 1 = dst + n*8
        leaq    (%rcx,%r12,8), %r11

        // row loop: while (i < n-1)
.Lrow_loop:
        cmpq    %r13, %r8
        jge     .Lrow_done

        // compute vector end: 1 + ((n-2) & ~3)
        movq    %r13, %rax          // n-2
        andq    $-4, %rax
        addq    $1, %rax            // rax = end column for vector (e.g., n=5 -> 1+(3&~3)=1+0=1, so vector part empty)

        // column j = 1
        movq    $1, %r9

        // ---- vector part ----
.Lvec_loop:
        cmpq    %rax, %r9
        jge     .Lscalar_pre

        // load up (i-1, j)
        leaq    (%rbx,%r9,8), %r14
        vmovupd (%r14), %ymm0

        // load down (i+1, j)
        leaq    (%r12,%r9,8), %r14
        vmovupd (%r14), %ymm1

        // load centre (i, j)
        leaq    (%r10,%r9,8), %r14
        vmovupd (%r14), %ymm2

        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0

        // left (i, j-1)
        leaq    -8(%r14), %r14
        vmovupd (%r14), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        // right (i, j+1)
        leaq    16(%r14), %r14
        vmovupd (%r14), %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        vmulpd  %ymm15, %ymm0, %ymm0

        // store to dest (i, j)
        leaq    (%r11,%r9,8), %r14
        vmovupd %ymm0, (%r14)

        addq    $4, %r9
        jmp     .Lvec_loop

        // ---- scalar tail ----
.Lscalar_pre:
        // scalar loop: while (j < n-1)   i.e. j < r12-1
        leaq    -1(%r12), %rax        // n-1
.Lscalar_loop:
        cmpq    %rax, %r9
        jge     .Lrow_done

        // centre
        leaq    (%r10,%r9,8), %r14
        movsd   (%r14), %xmm0

        // left
        leaq    -8(%r14), %r14
        addsd   (%r14), %xmm0

        // right
        leaq    16(%r14), %r14
        addsd   (%r14), %xmm0

        // up
        leaq    (%rbx,%r9,8), %r14
        addsd   (%r14), %xmm0

        // down
        leaq    (%r12,%r9,8), %r14
        addsd   (%r14), %xmm0

        mulsd   %xmm15, %xmm0

        // store
        leaq    (%r11,%r9,8), %r14
        movsd   %xmm0, (%r14)

        incq    %r9
        jmp     .Lscalar_loop

.Lrow_done:
        // advance all row pointers by 8*n
        movq    %r12, %rax
        shlq    $3, %rax              // 8*n
        addq    %rax, %rbx
        addq    %rax, %r10
        addq    %rax, %r12
        addq    %rax, %r11

        incq    %r8
        jmp     .Lrow_loop

        // after all rows: swap source and dest
.Lhalfstep_done:
        // swap rdx and rcx (source/dest)
        xchgq   %rdx, %rcx

        // decrement half-step counter
        decq    %rdi
        jnz     .Lhalfstep

        // restore registers and return
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d
