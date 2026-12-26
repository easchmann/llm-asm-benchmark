        .text
        .globl  histogram
        .type   histogram, @function
histogram:
        // Arguments:
        // rdi = n
        // rsi = data
        // rdx = nbins
        // rcx = hist

        // Clear hist array (counts are 0)
        mov     r8, rcx         // r8 = hist pointer
        mov     r9, rdx         // r9 = nbins counter
        pxor    xmm0, xmm0
        // Clear 128 bits at a time first to handle tail cleanly
        mov     r10, r9
        shr     r10, 1
        // fall into clear loop using 64-bit stores for simplicity and correctness
        mov     rax, r9
        xor     r10d, r10d
.Lclr_loop:
        cmp     r10, rax
        jge     .Lclr_done
        movq    $0, (r8, r10, 8)
        inc     r10
        jmp     .Lclr_loop
.Lclr_done:

        // rdi = n
        mov     r10, rdi
        xor     r11d, r11d      // index counter

.Lloop:
        cmp     r11, r10
        jge     .Ldone

        // load data[i] into rax
        mov     rax, (rsi, r11, 8)

        // increments counter
        incq    (rcx, rax, 8)

        inc     r11
        jmp     .Lloop

.Ldone:
        ret
        .size   histogram, .-histogram
