.section .text
.global histogram
.type histogram,@function

histogram:
    /* System V AMD64 calling convention:
     * RDI = n
     * RSI = data
     * RDX = nbins
     * RCX = hist
     */

    /* Save callee-saved registers we will use */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------------------------------------------------------
     * 1) Zero histogram (hist[0..nbins-1] = 0)
     * --------------------------------------------------------- */
    mov     %rcx, %r8          /* r8 = hist base */
    mov     %rdx, %r9          /* r9 = nbins */
    vxorps  %ymm0, %ymm0, %ymm0        /* ymm0 = 0 */
    mov     %r9, %r10
    shr     $2, %r10           /* r10 = nbins / 4 */
    test    %r10, %r10
    jz      .Lzero_rem
.Lzero_vec:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %r10
    jnz     .Lzero_vec
.Lzero_rem:
    and     $3, %r9            /* r9 = nbins % 4 */
    jz      .Lmain_loop_entry
    mov     %r9, %r10
.Lzero_scalar:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %r10
    jnz     .Lzero_scalar

    /* ---------------------------------------------------------
     * 2) Main histogram loop - process 4 elements per iteration
     *    using scalar loads but unrolled 4x
     * --------------------------------------------------------- */
.Lmain_loop_entry:
    mov     %rdi, %r10         /* r10 = n */
    shr     $2, %r10           /* r10 = n / 4 */
    test    %r10, %r10
    jz      .Lscalar_loop_entry

    mov     %rcx, %r11         /* r11 = hist base (keep) */
    mov     %rsi, %r12         /* r12 = data pointer */

.Lvec_loop:
    /* Load 4 indices */
    mov     (%r12), %rax
    mov     8(%r12), %rbx
    mov     16(%r12), %rbp
    mov     24(%r12), %r13
    add     $32, %r12

    /* Increment histogram counters */
    incq    (%r11,%rax,8)
    incq    (%r11,%rbx,8)
    incq    (%r11,%rbp,8)
    incq    (%r11,%r13,8)

    dec     %r10
    jnz     .Lvec_loop

    /* ---------------------------------------------------------
     * 3) Scalar remainder (n % 4)
     * --------------------------------------------------------- */
.Lscalar_loop_entry:
    mov     %rdi, %r10
    and     $3, %r10           /* r10 = n % 4 */
    jz      .Ldone
    mov     %rcx, %r11         /* hist base */
    mov     %rsi, %r12         /* data pointer */
    /* r12 already advanced by vector loop, but we need to compute correct position */
    /* Vector loop processed (n/4)*4 elements, so remainder starts at data + (n/4)*4 */
    mov     %rdi, %rax
    shr     $2, %rax
    shl     $2, %rax           /* rax = (n/4)*4 */
    lea     (%rsi,%rax,8), %r12 /* r12 = data + processed */

.Lscalar_loop:
    mov     (%r12), %rax
    incq    (%r11,%rax,8)
    add     $8, %r12
    dec     %r10
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper

    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size histogram, .-histogram
