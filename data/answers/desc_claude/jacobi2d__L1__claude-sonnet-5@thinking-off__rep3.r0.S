/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * repeat tsteps times:
 *   for interior (i,j): B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
 *   for interior (i,j): A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
 *
 * SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Strategy: scalar double loop, straightforward and correct.
 * (Vectorizing the 5-point stencil with unaligned neighbor loads is possible
 * but easy to get wrong; this version favors correctness.)
 */

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          /* r15 = tsteps */
    mov     %rsi, %r14          /* r14 = n */
    mov     %rdx, %r12          /* r12 = A */
    mov     %rcx, %r13          /* r13 = B */

    /* interior exists only if n >= 3 */
    cmp     $3, %r14
    jl      .Ldone

    test    %r15, %r15
    jle     .Ldone

    lea     -1(%r14), %rbx      /* rbx = n-1 : loop upper bound exclusive for i,j */

    mov     %r15, %r8           /* r8 = remaining tsteps */

.Ltstep_loop:
    /* ---------- Pass 1: B = f(A) ---------- */
    mov     $1, %r9              /* r9 = i */
.Lrow1:
    cmp     %rbx, %r9
    jge     .Lpass1_done

    mov     %r9, %rax
    imul    %r14, %rax           /* rax = i*n */
    lea     (%r12,%rax,8), %r10  /* r10 = &A[i*n]        (cur row) */
    mov     %rax, %rdi
    sub     %r14, %rdi
    lea     (%r12,%rdi,8), %r11  /* r11 = &A[(i-1)*n]    (up row) */
    mov     %rax, %rdi
    add     %r14, %rdi
    lea     (%r12,%rdi,8), %rdi  /* rdi = &A[(i+1)*n]    (down row) */
    lea     (%r13,%rax,8), %rsi  /* rsi = &B[i*n]        (B cur row) */

    mov     $1, %rdx             /* rdx = j */
.Lcol1:
    cmp     %rbx, %rdx
    jge     .Lrow1_next

    vmovsd  (%r10,%rdx,8), %xmm0        /* A[i][j] */
    vmovsd  -8(%r10,%rdx,8), %xmm1      /* A[i][j-1] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%rdx,8), %xmm1       /* A[i][j+1] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdi,%rdx,8), %xmm1        /* A[i+1][j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11,%rdx,8), %xmm1        /* A[i-1][j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .Lconst_pt2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)

    inc     %rdx
    jmp     .Lcol1

.Lrow1_next:
    inc     %r9
    jmp     .Lrow1

.Lpass1_done:
    /* ---------- Pass 2: A = f(B) ---------- */
    mov     $1, %r9
.Lrow2:
    cmp     %rbx, %r9
    jge     .Lpass2_done

    mov     %r9, %rax
    imul    %r14, %rax           /* rax = i*n */
    lea     (%r13,%rax,8), %r10  /* r10 = &B[i*n]        (cur row) */
    mov     %rax, %rdi
    sub     %r14, %rdi
    lea     (%r13,%rdi,8), %r11  /* r11 = &B[(i-1)*n]    (up row) */
    mov     %rax, %rdi
    add     %r14, %rdi
    lea     (%r13,%rdi,8), %rdi  /* rdi = &B[(i+1)*n]    (down row) */
    lea     (%r12,%rax,8), %rsi  /* rsi = &A[i*n]        (A cur row) */

    mov     $1, %rdx
.Lcol2:
    cmp     %rbx, %rdx
    jge     .Lrow2_next

    vmovsd  (%r10,%rdx,8), %xmm0        /* B[i][j] */
    vmovsd  -8(%r10,%rdx,8), %xmm1      /* B[i][j-1] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%rdx,8), %xmm1       /* B[i][j+1] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdi,%rdx,8), %xmm1        /* B[i+1][j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11,%rdx,8), %xmm1        /* B[i-1][j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .Lconst_pt2(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)

    inc     %rdx
    jmp     .Lcol2

.Lrow2_next:
    inc     %r9
    jmp     .Lrow2

.Lpass2_done:
    dec     %r8
    jnz     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 8
.Lconst_pt2:
    .double 0.2

    .size jacobi2d, .-jacobi2d
