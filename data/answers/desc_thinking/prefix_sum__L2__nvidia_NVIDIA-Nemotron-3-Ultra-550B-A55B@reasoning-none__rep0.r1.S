.text
.global prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* ------------------------------------------------------------
     * void prefix_sum(long n, const long *a, long *out)
     * System V AMD64 ABI:
     *   n   -> RDI
     *   a   -> RSI
     *   out -> RDX
     * ----------------------------------------------------------*/

    /* Quick exit for n == 1 (the minimum guaranteed by the spec). */
    cmp     $1, %rdi
    je      .L_n_eq_1

    /* -----------------------------------------------------------------
     * Scalar prologue: bring RSI (a) and RDX (out) to 32-byte alignment.
     * We process up to 3 elements one-by-one.
     * -----------------------------------------------------------------*/
    mov     %rsi, %r8                 /* r8  = current input pointer  */
    mov     %rdx, %r9                 /* r9  = current output pointer */
    xor     %rax, %rax                /* rax = running sum            */
    xor     %rcx, %rcx                /* rcx = elements processed     */

.align 4
.L_align_loop:
    /* Stop if we have processed all elements. */
    cmp     %rcx, %rdi
    je      .L_done

    /* Stop when both pointers are 32-byte aligned. */
    test    $31, %r8
    jnz     .L_do_scalar
    test    $31, %r9
    jnz     .L_do_scalar
    jmp     .L_aligned

.L_do_scalar:
    mov     (%r8), %r10
    add     %r10, %rax
    mov     %rax, (%r9)
    add     $8, %r8
    add     $8, %r9
    inc     %rcx
    jmp     .L_align_loop

/* ---------------------------------------------------------------------
 * Main vector loop (AVX2, 256-bit YMM registers, 4 x int64 per iter).
 * -------------------------------------------------------------------*/
.align 32
.L_aligned:
    /* Remaining elements. */
    sub     %rcx, %rdi                /* rdi = elements left          */
    /* Number of full 4-element vectors. */
    mov     %rdi, %rcx
    shr     $2, %rcx                  /* rcx = vector count           */
    test    %rcx, %rcx
    jz      .L_tail

    vxorps  %xmm0, %xmm0, %xmm0       /* xmm0 = running sum (zero)    */

.align 32
.L_vec_loop:
    /* Load 4 elements from input. */
    vmovdqu (%r8), %ymm1
    add     $32, %r8

    /* Broadcast running sum to all 4 lanes of a YMM register. */
    vpbroadcastq %rax, %ymm2

    /* Add running sum to the loaded vector. */
    vpaddq  %ymm2, %ymm1, %ymm1

    /* Inclusive scan inside the vector (ymm1). */
    vpslldq $8, %ymm1, %ymm3
    vpaddq  %ymm1, %ymm3, %ymm3
    vpslldq $16, %ymm3, %ymm4
    vpaddq  %ymm3, %ymm4, %ymm4

    /* Store the scanned vector. */
    vmovdqu %ymm4, (%r9)
    add     $32, %r9

    /* Extract the last element of ymm4 to update running sum. */
    vextracti128 $1, %ymm4, %xmm5
    vpextrq  $1, %xmm5, %rax          /* rax = new running sum        */

    dec     %rcx
    jnz     .L_vec_loop

    /* -----------------------------------------------------------------
     * Tail: handle remaining 0-3 elements with scalar code.
     * -----------------------------------------------------------------*/
.L_tail:
    /* Remaining elements after vector loop. */
    and     $3, %rdi                  /* rdi = 0..3                   */
    test    %rdi, %rdi
    jz      .L_done

.L_tail_loop:
    mov     (%r8), %r10
    add     %r10, %rax
    mov     %rax, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rdi
    jnz     .L_tail_loop

.L_done:
    vzeroupper
    ret

/* ---------------------------------------------------------------------
 * Special case n == 1: single load/add/store.
 * ---------------------------------------------------------------------*/
.L_n_eq_1:
    mov     (%rsi), %rax
    mov     %rax, (%rdx)
    ret

.size prefix_sum, .-prefix_sum
