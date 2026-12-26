.section .rodata
.align 32
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers and align stack to 16 bytes */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = tsteps
       rsi = n
       rdx = A
       rcx = B
    */
    movq    %rdi, %rbx        /* rbx = tsteps */
    movq    %rsi, %r12        /* r12 = n */
    movq    %rdx, %r13        /* r13 = A */
    movq    %rcx, %r14        /* r14 = B */

    /* Row stride in bytes = n * 8 */
    movq    %r12, %r15
    shlq    $3, %r15          /* r15 = n * 8 */

    /* Broadcast 0.2 to ymm15 */
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

.Ltsteps_loop:
    /* ---------- Pass 1: B from A ---------- */
    movq    %r13, %rdi        /* src = A */
    movq    %r14, %rsi        /* dst = B */

    /* i = 1 .. n-2 */
    movq    $1, %r9           /* r9 = i */
    movq    %r12, %rax
    subq    $2, %rax          /* rax = n-2 */
    cmpq    %r9, %rax
    jl      .Lpass1_done      /* n < 3 (should not happen per spec) */

.Lpass1_row_loop:
    /* Row pointers for source */
    movq    %r9, %rax
    imulq   %r15, %rax        /* rax = i * row_stride */
    leaq    (%rdi,%rax), %r10     /* r10 = src_current */
    leaq    (%rsi,%rax), %r11     /* r11 = dst_current */
    /* r8 = src_up = src_current - row_stride */
    movq    %r10, %r8
    subq    %r15, %r8
    /* rdx = src_down = src_current + row_stride */
    leaq    (%r10,%r15), %rdx

    /* Vectorized loop: j = 1 .. n-5 step 4 */
    movq    $1, %rcx          /* rcx = j */
    movq    %r12, %rax
    subq    $5, %rax          /* rax = n-5 */
    cmpq    $1, %rax
    jl      .Lpass1_scalar_loop

.Lpass1_vec_loop:
    vmovupd (%r10,%rcx,8), %ymm0          /* center */
    vmovupd -8(%r10,%rcx,8), %ymm1        /* left */
    vmovupd 8(%r10,%rcx,8), %ymm2         /* right */
    vmovupd (%r8,%rcx,8), %ymm3           /* up */
    vmovupd (%rdx,%rcx,8), %ymm4          /* down */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx
    cmpq    %rcx, %rax
    jge     .Lpass1_vec_loop

.Lpass1_scalar_loop:
    movq    %r12, %rax
    subq    $2, %rax          /* rax = n-2 */
.Lpass1_scalar_body:
    cmpq    %rcx, %rax
    jl      .Lpass1_row_done

    vmovsd  (%r10,%rcx,8), %xmm0          /* center */
    vmovsd  -8(%r10,%rcx,8), %xmm1        /* left */
    vmovsd  8(%r10,%rcx,8), %xmm2         /* right */
    vmovsd  (%r8,%rcx,8), %xmm3           /* up */
    vmovsd  (%rdx,%rcx,8), %xmm4          /* down */

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  const_0_2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lpass1_scalar_body

.Lpass1_row_done:
    incq    %r9
    movq    %r12, %rax
    subq    $2, %rax
    cmpq    %r9, %rax
    jge     .Lpass1_row_loop

.Lpass1_done:

    /* ---------- Pass 2: A from B ---------- */
    movq    %r14, %rdi        /* src = B */
    movq    %r13, %rsi        /* dst = A */

    movq    $1, %r9           /* r9 = i */
    movq    %r12, %rax
    subq    $2, %rax          /* rax = n-2 */
    cmpq    %r9, %rax
    jl      .Lpass2_done

.Lpass2_row_loop:
    movq    %r9, %rax
    imulq   %r15, %rax
    leaq    (%rdi,%rax), %r10
    leaq    (%rsi,%rax), %r11
    movq    %r10, %r8
    subq    %r15, %r8
    leaq    (%r10,%r15), %rdx

    movq    $1, %rcx
    movq    %r12, %rax
    subq    $5, %rax
    cmpq    $1, %rax
    jl      .Lpass2_scalar_loop

.Lpass2_vec_loop:
    vmovupd (%r10,%rcx,8), %ymm0
    vmovupd -8(%r10,%rcx,8), %ymm1
    vmovupd 8(%r10,%rcx,8), %ymm2
    vmovupd (%r8,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)

    addq    $4, %rcx
    cmpq    %rcx, %rax
    jge     .Lpass2_vec_loop

.Lpass2_scalar_loop:
    movq    %r12, %rax
    subq    $2, %rax
.Lpass2_scalar_body:
    cmpq    %rcx, %rax
    jl      .Lpass2_row_done

    vmovsd  (%r10,%rcx,8), %xmm0
    vmovsd  -8(%r10,%rcx,8), %xmm1
    vmovsd  8(%r10,%rcx,8), %xmm2
    vmovsd  (%r8,%rcx,8), %xmm3
    vmovsd  (%rdx,%rcx,8), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  const_0_2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lpass2_scalar_body

.Lpass2_row_done:
    incq    %r9
    movq    %r12, %rax
    subq    $2, %rax
    cmpq    %r9, %rax
    jge     .Lpass2_row_loop

.Lpass2_done:

    /* Next time step */
    decq    %rbx
    jnz     .Ltsteps_loop

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
