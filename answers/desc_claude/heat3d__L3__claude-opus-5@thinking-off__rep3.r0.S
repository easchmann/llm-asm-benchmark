    .text
    .globl heat3d
    .type   heat3d, @function

/* ---------------------------------------------------------------
   void heat3d(long tsteps, long n, double *A, double *B)
       rdi = tsteps, rsi = n, rdx = A, rcx = B

   Register allocation inside the sweeps:
       %r8  = A            %r9  = B
       %r14 = remaining timesteps
       %r15 = n-1          (exclusive loop bound for i and j)
       %rbx = +n*8         (byte stride of the j axis)
       %rbp = +n*n*8       (byte stride of the i axis)
       %rax = -n*8         (negative j stride, used as index reg)
       %rcx = -n*n*8       (negative i stride, used as index reg)
       %r10 = i            %r11 = j
       %r12 = i*(n*n*8)    %r13 = byte offset of element (i,j,1)
       %rdi = src row ptr  %rsi = dst row ptr
       %rdx = elements left in the row
       %ymm13 = 0.125 broadcast

   One sweep src -> dst.  The arithmetic is performed in exactly the
   order of the reference C expression

      dst = 0.125*((s[i+1]-2*s)+s[i-1])
          + 0.125*((s[j+1]-2*s)+s[j-1])
          + 0.125*((s[k+1]-2*s)+s[k-1])
          + s

   so the result is bit-for-bit identical to the scalar reference.
   (2*s is formed as s+s, which is exact.)
   --------------------------------------------------------------- */

    .macro SWEEP s, d
        movq    $1, %r10
        movq    %rbp, %r12              /* i = 1 -> i*si */
.Lip\@:
        cmpq    %r15, %r10
        jge     .Lid\@

        movq    $1, %r11
        movq    %r12, %r13
        addq    %rbx, %r13              /* + j*sj, j = 1 */
        addq    $8, %r13                /* + k = 1       */
.Ljp\@:
        cmpq    %r15, %r11
        jge     .Ljd\@

        movq    \s, %rdi
        addq    %r13, %rdi
        movq    \d, %rsi
        addq    %r13, %rsi
        movq    %r15, %rdx
        decq    %rdx                    /* n-2 interior points */

        /* ---- 4 doubles at a time ---- */
.Lvp\@:
        cmpq    $4, %rdx
        jl      .Lvd\@

        vmovupd (%rdi), %ymm0           /* centre            */
        vaddpd  %ymm0, %ymm0, %ymm4     /* 2*centre (exact)  */

        vmovupd (%rdi,%rbp), %ymm1      /* i+1 */
        vsubpd  %ymm4, %ymm1, %ymm1
        vaddpd  (%rdi,%rcx), %ymm1, %ymm1   /* i-1 */
        vmulpd  %ymm13, %ymm1, %ymm1

        vmovupd (%rdi,%rbx), %ymm2      /* j+1 */
        vsubpd  %ymm4, %ymm2, %ymm2
        vaddpd  (%rdi,%rax), %ymm2, %ymm2   /* j-1 */
        vmulpd  %ymm13, %ymm2, %ymm2

        vmovupd 8(%rdi), %ymm3          /* k+1 */
        vsubpd  %ymm4, %ymm3, %ymm3
        vaddpd  -8(%rdi), %ymm3, %ymm3  /* k-1 */
        vmulpd  %ymm13, %ymm3, %ymm3

        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)

        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rdx
        jmp     .Lvp\@

        /* ---- scalar remainder ---- */
.Lvd\@:
        testq   %rdx, %rdx
        jle     .Lsd\@
.Lsp\@:
        vmovsd  (%rdi), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm4

        vmovsd  (%rdi,%rbp), %xmm1
        vsubsd  %xmm4, %xmm1, %xmm1
        vaddsd  (%rdi,%rcx), %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1

        vmovsd  (%rdi,%rbx), %xmm2
        vsubsd  %xmm4, %xmm2, %xmm2
        vaddsd  (%rdi,%rax), %xmm2, %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2

        vmovsd  8(%rdi), %xmm3
        vsubsd  %xmm4, %xmm3, %xmm3
        vaddsd  -8(%rdi), %xmm3, %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3

        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)

        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rdx
        jnz     .Lsp\@
.Lsd\@:
        addq    %rbx, %r13              /* next j row */
        incq    %r11
        jmp     .Ljp\@
.Ljd\@:
        addq    %rbp, %r12              /* next i plane */
        incq    %r10
        jmp     .Lip\@
.Lid\@:
    .endm


heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r14              /* tsteps */
        movq    %rdx, %r8               /* A      */
        movq    %rcx, %r9               /* B      */

        movq    %rsi, %r15
        decq    %r15                    /* n-1 */

        movq    %rsi, %rbx
        shlq    $3, %rbx                /* sj = n*8   */
        movq    %rbx, %rbp
        imulq   %rsi, %rbp              /* si = n*n*8 */

        movq    %rbx, %rax
        negq    %rax                    /* -sj */
        movq    %rbp, %rcx
        negq    %rcx                    /* -si */

        vbroadcastsd .LC0125(%rip), %ymm13

        cmpq    $2, %r15                /* n < 3 : nothing to do */
        jl      .Lret
        testq   %r14, %r14
        jle     .Lret

.Louter:
        SWEEP   %r8, %r9                /* A -> B */
        SWEEP   %r9, %r8                /* B -> A */
        decq    %r14
        jnz     .Louter

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.LC0125:
    .quad   0x3FC0000000000000           /* 0.125 */

    .section .note.GNU-stack,"",@progbits
