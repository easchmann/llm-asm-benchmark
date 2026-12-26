/* histogram.S - x86-64 AVX2 implementation of histogram function
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI calling convention:
 *   RDI = n
 *   RSI = data
 *   RDX = nbins
 *   RCX = hist
 */

.section .text
.globl histogram
.type histogram, @function

histogram:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx            /* save RBX (will hold hist base) */
    pushq   %rbp            /* save RBP (will hold nbins) */
    pushq   %r12            /* save R12 (will hold n) */
    pushq   %r13            /* save R13 (will hold data) */

    /* ---------- Copy arguments to callee-saved registers ------- */
    movq    %rcx, %rbx      /* RBX = hist base address */
    movq    %rdx, %rbp      /* RBP = nbins */
    movq    %rdi, %r12      /* R12 = n */
    movq    %rsi, %r13      /* R13 = data pointer */

    /* ---------- Zero-initialise hist[] with AVX2 (4 bins/iter) -- */
    vxorpd  %ymm0, %ymm0, %ymm0        /* YMM0 = 4 x 64-bit zeros */

    movq    %rbp, %rax                /* RAX = nbins */
    shrq    $2, %rax                  /* RAX = nbins / 4 (vector iterations) */
    xorq    %rcx, %rcx                /* RCX = byte offset into hist (0, 32, 64, ...) */

    testq   %rax, %rax
    jz      .L_zero_remainder

.L_zero_vec_loop:
    vmovdqu %ymm0, (%rbx, %rcx)       /* store 4 zeros (unaligned, 32 bytes) */
    addq    $32, %rcx                 /* advance byte offset by 32 */
    decq    %rax
    jnz     .L_zero_vec_loop

.L_zero_remainder:
    andq    $3, %rbp                  /* RBP = nbins % 4 (0..3) */
    testq   %rbp, %rbp
    jz      .L_accumulate

.L_zero_scalar_loop:
    movq    $0, (%rbx, %rcx)          /* scalar store of one zero */
    addq    $8, %rcx                  /* advance by 8 bytes */
    decq    %rbp
    jnz     .L_zero_scalar_loop

    /* ---------- Histogram accumulation (scalar loop) ----------- */
.L_accumulate:
    movq    %r13, %rsi                /* RSI = data pointer */
    movq    %r12, %rdi                /* RDI = loop counter (n) */
    movq    %rbx, %rcx                /* RCX = hist base address */

    testq   %rdi, %rdi
    jz      .L_done

.L_accum_loop:
    movq    (%rsi), %rax              /* load data[i] (0 <= RAX < nbins) */
    incq    (%rcx, %rax, 8)           /* hist[data[i]]++ */
    addq    $8, %rsi                  /* advance data pointer */
    decq    %rdi
    jnz     .L_accum_loop

    /* ---------- Epilogue: restore callee-saved registers ------- */
.L_done:
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
