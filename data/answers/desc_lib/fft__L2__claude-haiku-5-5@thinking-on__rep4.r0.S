# void fft(long n, const double *tw, const double *x, double *y)
#
# Iterative radix-2 decimation-in-time FFT.
#   1. Bit-reverse copy x into y.
#   2. In-place butterflies on y, using twiddle tw[j*(n/len)].
#
# Arguments (System V): rdi = n, rsi = tw, rdx = x, rcx = y
# Complex numbers are interleaved (re, im) doubles, 16 bytes each.
# Uses SSE2 scalar double-precision arithmetic only. No calls.

        .text
        .globl  fft
        .type   fft, @function

fft:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # ------------------------------------------------------------
        # Phase 1: bit-reversal permutation, y[rev(i)] = x[i]
        #   r8  = j (bit-reversed counter)
        #   r9  = i
        #   r10 = bit mask
        # ------------------------------------------------------------
        xor     %r8d, %r8d
        xor     %r9d, %r9d
copy_loop:
        cmp     %rdi, %r9
        jge     copy_done

        mov     %r9, %rax
        shl     $4, %rax
        movupd  (%rdx,%rax), %xmm0      # x[i]
        mov     %r8, %rax
        shl     $4, %rax
        movupd  %xmm0, (%rcx,%rax)     # y[j] = x[i]

        # next bit-reversed index: j = next(j)
        mov     %rdi, %r10
        shr     $1, %r10
bitloop:
        test    %r8, %r10
        jz      bitdone
        xor     %r10, %r8
        shr     $1, %r10
        jmp     bitloop
bitdone:
        or      %r10, %r8
        inc     %r9
        jmp     copy_loop
copy_done:

        # ------------------------------------------------------------
        # Phase 2: butterfly stages
        #   r12 = step = n/len (starts at n/2 for len = 2)
        #   r13 = len
        #   r11 = half = len/2
        #   r9  = half in bytes = half*16
        #   r14 = i (group base)
        #   r15 = j (index within group)
        #   r8  = t = j*step (twiddle index)
        #   rsi = tw, rcx = y
        # ------------------------------------------------------------
        mov     %rdi, %r12
        shr     $1, %r12                # step = n/2
        mov     $2, %r13                # len = 2

stage_loop:
        cmp     %rdi, %r13              # while len <= n
        jg      fft_done

        mov     %r13, %r11
        shr     $1, %r11                # half = len/2
        mov     %r11, %r9
        shl     $4, %r9                 # half*16 bytes

        xor     %r14d, %r14d            # i = 0
outer_loop:
        cmp     %rdi, %r14
        jge     outer_done

        xor     %r15d, %r15d            # j = 0
        xor     %r8d, %r8d              # t = 0
inner_loop:
        cmp     %r11, %r15
        jge     inner_done

        # twiddle w = tw[t]
        mov     %r8, %rax
        shl     $4, %rax
        movsd   (%rsi,%rax), %xmm0     # wr
        movsd   8(%rsi,%rax), %xmm1     # wi

        # u = &y[i+j], v = &y[i+j+half]
        mov     %r14, %rax
        add     %r15, %rax
        shl     $4, %rax                # p = (i+j)*16
        lea     (%rcx,%rax), %rbx       # rbx = &u
        add     %r9, %rax               # q = p + half*16
        lea     (%rcx,%rax), %rbp       # rbp = &v

        # t = v * w
        movsd   (%rbp), %xmm2           # vr
        movsd   8(%rbp), %xmm3          # vi
        movapd  %xmm2, %xmm4
        mulsd   %xmm0, %xmm4            # vr*wr
        movapd  %xmm3, %xmm5
        mulsd   %xmm1, %xmm5            # vi*wi
        subsd   %xmm5, %xmm4            # tr = vr*wr - vi*wi
        mulsd   %xmm1, %xmm2            # vr*wi
        mulsd   %xmm0, %xmm3            # vi*wr
        addsd   %xmm3, %xmm2            # ti = vr*wi + vi*wr

        # butterfly
        movsd   (%rbx), %xmm6           # ur
        movsd   8(%rbx), %xmm7          # ui
        movapd  %xmm6, %xmm8
        addsd   %xmm4, %xmm8            # ur + tr
        movapd  %xmm7, %xmm9
        addsd   %xmm2, %xmm9            # ui + ti
        subsd   %xmm4, %xmm6            # ur - tr
        subsd   %xmm2, %xmm7            # ui - ti

        movsd   %xmm8, (%rbx)
        movsd   %xmm9, 8(%rbx)
        movsd   %xmm6, (%rbp)
        movsd   %xmm7, 8(%rbp)

        add     %r12, %r8               # t += step
        inc     %r15
        jmp     inner_loop
inner_done:
        add     %r13, %r14              # i += len
        jmp     outer_loop
outer_done:
        shr     $1, %r12                # step /= 2
        shl     $1, %r13                # len *= 2
        jmp     stage_loop

fft_done:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   fft, .-fft

        .section .note.GNU-stack,"",@progbits
