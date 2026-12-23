/*
 *  jacobi2d.S  –  GNU‐as, AT&T syntax, x86-64 Linux, System V ABI
 *
 *  void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *  Interior points (1 ≤ i,j ≤ n-2) are updated:
 *
 *      repeat tsteps times:
 *          B[i,j] = 0.2 * ( A[i,j] + A[i-1,j] + A[i+1,j] + A[i,j-1] + A[i,j+1] )
 *          A[i,j] = 0.2 * ( B[i,j] + B[i-1,j] + B[i+1,j] + B[i,j-1] + B[i,j+1] )
 *
 *  Borders are never written.
 *
 *  Uses AVX2 (256-bit YMM, 4 doubles per vector).  Fallback to scalar
 *  for n < 8 or odd n to avoid complexity; for the inner part of each
 *  row we process 4 doubles at a time.
 */
#include <x86intrin.h>         /* only for the .macro, not linked */

    .text
    .globl  jacobi2d
    .type   jacobi2d,@function
    .align  32

jacobi2d:
    /* ------------------------------------------------------------
     *  Register map (System V AMD64 ABI)
     * ------------------------------------------------------------
     *  rdi = tsteps        (will be copied to rbx)
     *  rsi = n             (will be copied to rbp)
     *  rdx = A (double *)
     *  rcx = B (double *)
     *
     *  Callee-saved we use: rbx, rbp, r12, r13, r14, r15
     * ------------------------------------------------------------ */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    .cfi_offset rbx, -8
    .cfi_offset rbp, -16
    .cfi_offset r12, -24
    .cfi_offset r13, -32
    .cfi_offset r14, -40
    .cfi_offset r15, -48

    mov     %rdi, %rbx            /* tsteps */
    mov     %rsi, %rbp            /* n */
    mov     %rdx, %r12            /* A */
    mov     %rcx, %r13            /* B */

    /* if n < 8 -> scalar fallback (simpler, rare) */
    cmp     $8, %rbp
    jl      .L_scalar_outer

    /* Pre-compute constants */
    vmovsd  .Lc_0p2(%rip), %xmm0          /* 0.2 */
    vbroadcastsd %xmm0, %ymm0             /* ymm0 = 0.2 * 4 */
    vxorpd  %ymm1, %ymm1, %ymm1           /* zero */

    /* row_stride = n * 8  (bytes) */
    lea     (%rbp,%rbp,4), %r14           /* r14 = 5*n */
    shl     $3, %r14                      /* r14 = 40*n = row_stride*5? wait -> better: */
    /* Actually compute row_stride = n*8 once */
    mov     %rbp, %r15
    shl     $3, %r15                      /* r15 = row_stride (bytes) */

    /* ymm2..ymm7 will hold the 5 neighbours during the vector loop */
    /* We will keep pointers in registers:
     *   r12 = A base, r13 = B base
     *   For each row i we need:
     *      cur  = base + i*row_stride
     *      up   = cur - row_stride
     *      down = cur + row_stride
     */

.L_tsteps_loop:
    /* ------------------------------------------------------------
     *  Step 1:  B <- 0.2*(A + 4-neighbours)
     *  read from A (r12), write to B (r13)
     * ------------------------------------------------------------ */
    mov     %r12, %rdi            /* src base = A */
    mov     %r13, %rsi            /* dst base = B */
    call    .L_kernel             /* updates interior of B from A */

    /* ------------------------------------------------------------
     *  Step 2:  A <- 0.2*(B + 4-neighbours)
     *  read from B (r13), write to A (r12)
     * ------------------------------------------------------------ */
    mov     %r13, %rdi            /* src base = B */
    mov     %r12, %rsi            /* dst base = A */
    call    .L_kernel             /* updates interior of A from B */

    dec     %rbx
    jnz     .L_tsteps_loop

    jmp     .L_exit

/* ============================================================
 *  .L_kernel
 *  Input:  rdi = src base (read-only)
 *          rsi = dst base (write)
 *          rbp = n
 *          r15 = row_stride (bytes)
 *          ymm0 = 0.2
 *  Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm1-ymm7
 * ============================================================ */
.L_kernel:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    .cfi_offset rbx, -56
    .cfi_offset r12, -64
    .cfi_offset r13, -72
    .cfi_offset r14, -80

    mov     %rdi, %r12            /* src */
    mov     %rsi, %r13            /* dst */
    mov     %rbp, %r14            /* n */

    /* We iterate rows i = 1 .. n-2 */
    xor     %rax, %rax            /* i = 0 */
    inc     %rax                  /* i = 1 */

.L_row_loop:
    cmp     %r14, %rax
    jge     .L_row_done           /* i >= n-1? actually stop at n-1 (exclusive n-1) -> i <= n-2 */
    /* check i == n-1 */
    lea     -1(%r14), %rcx
    cmp     %rcx, %rax
    jge     .L_row_done

    /* Compute base pointers for this row */
    /* cur = src + i*row_stride */
    mov     %rax, %rcx
    imul    %r15, %rcx            /* rcx = i*row_stride */
    lea     (%r12,%rcx), %r8      /* r8 = cur_src */
    lea     (%r13,%rcx), %r9      /* r9 = cur_dst */
    lea     -1(%rax), %rdx
    imul    %r15, %rdx
    lea     (%r12,%rdx), %r10     /* r10 = up_src */
    lea     1(%rax), %rdx
    imul    %r15, %rdx
    lea     (%r12,%rdx), %r11     /* r11 = down_src */

    /* Vectorised inner loop: columns j = 1 .. n-2, step 4 */
    /* We'll process while j+3 <= n-2  i.e. j <= n-5 */
    mov     %r14, %rcx
    sub     $5, %rcx              /* rcx = n-5 */
    xor     %rdx, %rdx            /* j = 0 */
    inc     %rdx                  /* j = 1 */

.L_vec_col_loop:
    cmp     %rcx, %rdx
    jg      .L_scalar_tail        /* j > n-5 -> tail */

    /* Load 5 vectors: center, left, right, up, down */
    /* center = [j .. j+3] */
    vmovupd (%r8,%rdx,8), %ymm1
    /* left = [j-1 .. j+2] */
    vmovupd -8(%r8,%rdx,8), %ymm2
    /* right = [j+1 .. j+4] */
    vmovupd 8(%r8,%rdx,8), %ymm3
    /* up */
    vmovupd (%r10,%rdx,8), %ymm4
    /* down */
    vmovupd (%r11,%rdx,8), %ymm5

    /* sum = center + left + right + up + down */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    /* multiply by 0.2 */
    vmulpd  %ymm0, %ymm1, %ymm1

    /* store */
    vmovupd %ymm1, (%r9,%rdx,8)

    add     $4, %rdx
    jmp     .L_vec_col_loop

.L_scalar_tail:
    /* Scalar cleanup for last up to 3 columns (j = n-4 .. n-2) */
    mov     %r14, %rcx
    sub     $1, %rcx              /* n-1 (exclusive upper bound for interior) */
.L_scalar_col_loop:
    cmp     %rcx, %rdx
    jge     .L_next_row

    /* Load five doubles */
    vmovsd  (%r8,%rdx,8), %xmm1          /* center */
    vmovsd  -8(%r8,%rdx,8), %xmm2        /* left */
    vmovsd  8(%r8,%rdx,8), %xmm3         /* right */
    vmovsd  (%r10,%rdx,8), %xmm4         /* up */
    vmovsd  (%r11,%rdx,8), %xmm5         /* down */

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r9,%rdx,8)

    inc     %rdx
    jmp     .L_scalar_col_loop

.L_next_row:
    inc     %rax
    jmp     .L_row_loop

.L_row_done:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

/* ============================================================
 *  Scalar fallback for tiny n (n < 8)
 * ============================================================ */
.L_scalar_outer:
    /* r12=A, r13=B, rbp=n, rbx=tsteps */
    mov     %rbp, %r14            /* n */
    mov     %rbx, %r15            /* tsteps */

.L_scalar_tsteps:
    /* B from A */
    mov     %r12, %rdi
    mov     %r13, %rsi
    call    .L_scalar_kernel

    /* A from B */
    mov     %r13, %rdi
    mov     %r12, %rsi
    call    .L_scalar_kernel

    dec     %r15
    jnz     .L_scalar_tsteps
    jmp     .L_exit

.L_scalar_kernel:
    /* rdi=src, rsi=dst, r14=n */
    push    %rbx
    push    %rbp
    .cfi_offset rbx, -88
    .cfi_offset rbp, -96
    mov     %rdi, %rbx
    mov     %rsi, %rbp
    mov     %r14, %rcx            /* n */
    xor     %rax, %rax
    inc     %rax                  /* i=1 */
.L_si_row:
    cmp     %rcx, %rax
    jge     .L_si_done
    lea     -1(%rcx), %rdx
    cmp     %rdx, %rax
    jge     .L_si_done

    /* row stride */
    mov     %rax, %rdi
    imul    $8, %rdi
    imul    %rcx, %rdi            /* rdi = i*n*8 */
    lea     (%rbx,%rdi), %r8      /* src cur */
    lea     (%rbp,%rdi), %r9      /* dst cur */
    lea     -1(%rax), %rdi
    imul    $8, %rdi
    imul    %rcx, %rdi
    lea     (%rbx,%rdi), %r10     /* src up */
    lea     1(%rax), %rdi
    imul    $8, %rdi
    imul    %rcx, %rdi
    lea     (%rbx,%rdi), %r11     /* src down */

    xor     %rdx, %rdx
    inc     %rdx                  /* j=1 */
.L_si_col:
    cmp     %rcx, %rdx
    jge     .L_si_next_row
    lea     -1(%rcx), %rdi
    cmp     %rdi, %rdx
    jge     .L_si_next_row

    vmovsd  (%r8,%rdx,8), %xmm1
    vmovsd  -8(%r8,%rdx,8), %xmm2
    vmovsd  8(%r8,%rdx,8), %xmm3
    vmovsd  (%r10,%rdx,8), %xmm4
    vmovsd  (%r11,%rdx,8), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1

    vmulsd  .Lc_0p2(%rip), %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rdx,8)

    inc     %rdx
    jmp     .L_si_col
.L_si_next_row:
    inc     %rax
    jmp     .L_si_row
.L_si_done:
    pop     %rbp
    pop     %rbx
    ret

.L_exit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align  16
.Lc_0p2:
    .long   0x9999999a      /* 0.2 in double (low 32 bits of mantissa) */
    .long   0x3fc99999      /* exponent/sign */

    .size   jacobi2d, .-jacobi2d
