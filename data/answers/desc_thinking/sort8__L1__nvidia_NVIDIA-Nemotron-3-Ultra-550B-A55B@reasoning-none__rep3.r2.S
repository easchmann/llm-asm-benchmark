/*
 * sort8: sort each consecutive group of 8 int64_t elements in-place.
 * System V AMD64 ABI: rdi = n (multiple of 8), rsi = a (int64_t*).
 * Uses AVX2 for load/store and a 19-comparator sorting network in GP registers.
 */

.text
.global sort8
.type   sort8, @function
.align  32
sort8:
    /* rdi = n, rsi = a */
    test    %rdi, %rdi
    jz      .Ldone

    mov     %rdi, %rcx        /* rcx = n */
    shr     $3, %rcx          /* rcx = n / 8 (number of groups) */
    test    %rcx, %rcx
    jz      .Ldone

.Loop:
    /* Load 8 int64_t (64 bytes) into %ymm0 */
    vmovdqu (%rsi), %ymm0

    /* Extract the 8 lanes to general-purpose registers */
    vmovq   %xmm0, %rax       /* lane 0 */
    vpextrq $1, %xmm0, %rbx   /* lane 1 */
    vpextrq $2, %xmm0, %rcx   /* lane 2 */
    vpextrq $3, %xmm0, %rdx   /* lane 3 */
    vpextrq $4, %xmm0, %rsi   /* lane 4 */
    vpextrq $5, %xmm0, %rdi   /* lane 5 */
    vpextrq $6, %xmm0, %r8    /* lane 6 */
    vpextrq $7, %xmm0, %r9    /* lane 7 */

    /* 19-comparator optimal sorting network for 8 elements.
       Macro CE(x,y) exchanges x and y so that x <= y (signed). */
    .macro CE a b
        cmp     \a, \b
        cmovg   \a, %r10
        cmovg   \b, \a
        cmovg   %r10, \b
    .endm

    /* Stage 1 */
    CE %rax, %rbx
    CE %rcx, %rdx
    CE %rsi, %rdi
    CE %r8,  %r9
    /* Stage 2 */
    CE %rax, %rcx
    CE %rbx, %rdx
    CE %rsi, %r8
    CE %rdi, %r9
    /* Stage 3 */
    CE %rbx, %rcx
    CE %rdi, %r8
    /* Stage 4 */
    CE %rax, %rsi
    CE %rbx, %rdi
    CE %rcx, %r8
    CE %rdx, %r9
    /* Stage 5 */
    CE %rbx, %rsi
    CE %rcx, %rdi
    /* Stage 6 */
    CE %rcx, %rsi
    CE %rdx, %rdi
    /* Stage 7 */
    CE %rdi, %r8
    /* Stage 8 */
    CE %rbx, %rcx
    CE %rsi, %rdi
    /* Stage 9 */
    CE %rcx, %rsi

    /* Pack sorted registers back into %xmm0 / %ymm0 */
    vmovq   %rax, %xmm0
    vpinsrq $1, %rbx, %xmm0, %xmm0
    vpinsrq $2, %rcx, %xmm0, %xmm0
    vpinsrq $3, %rdx, %xmm0, %xmm0
    vpinsrq $4, %rsi, %xmm0, %xmm0
    vpinsrq $5, %rdi, %xmm0, %xmm0
    vpinsrq $6, %r8,  %xmm0, %xmm0
    vpinsrq $7, %r9,  %xmm0, %xmm0

    /* Store 64 bytes using original pointer in %rsi */
    vmovdqu %ymm0, (%rsi)

    /* Advance to next group (8 * 8 = 64 bytes) */
    add     $64, %rsi
    dec     %rcx
    jnz     .Loop

.Ldone:
    ret
.size sort8, .-sort8
