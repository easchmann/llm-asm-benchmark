/* histogram.S - x86-64 histogram implementation */
/* System V AMD64 ABI: rdi=n, rsi=data, rdx=nbins, rcx=hist */

.section .text
.globl histogram
.type histogram, @function
.align 16

histogram:
    /* Save arguments into caller-saved registers for zeroing loop */
    mov     r8, rcx             /* r8 = hist */
    mov     r9, rdx             /* r9 = nbins */
    mov     r10, rdi            /* r10 = n */
    mov     r11, rsi            /* r11 = data */

    /* Zero hist[0..nbins-1] using rep stosq */
    xor     eax, eax            /* value 0 */
    mov     rdi, r8             /* destination = hist */
    mov     rcx, r9             /* count = nbins */
    rep stosq

    /* Restore arguments for main loop */
    mov     rdi, r10            /* rdi = n */
    mov     rsi, r11            /* rsi = data */
    mov     rcx, r8             /* rcx = hist */
    /* rdx = nbins (unchanged) */

    /* Main loop: process 4 elements per iteration */
    test    rdi, rdi
    jz      .Ldone

    .align 16
.Lloop4:
    cmp     rdi, 4
    jb      .Lremainder

    /* Prefetch next cache line of data */
    prefetcht0 [rsi + 64]

    /* Load 4 indices */
    mov     r8, [rsi]
    mov     r9, [rsi + 8]
    mov     r10, [rsi + 16]
    mov     r11, [rsi + 24]

    /* Increment 4 histogram bins */
    inc     qword ptr [rcx + r8*8]
    inc     qword ptr [rcx + r9*8]
    inc     qword ptr [rcx + r10*8]
    inc     qword ptr [rcx + r11*8]

    add     rsi, 32             /* advance data pointer */
    sub     rdi, 4              /* decrement counter */
    jmp     .Lloop4

.Lremainder:
    test    rdi, rdi
    jz      .Ldone
    mov     r8, [rsi]
    inc     qword ptr [rcx + r8*8]
    add     rsi, 8
    dec     rdi
    jmp     .Lremainder

.Ldone:
    ret

.size histogram, .-histogram
