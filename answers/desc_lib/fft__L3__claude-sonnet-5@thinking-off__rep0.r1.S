# void fft(long n, const double *tw, const double *x, double *y)
#
# Recursive radix-2 Cooley-Tukey FFT (decimation in time), unnormalised.
# DFT: y[k] = sum_{j=0}^{n-1} x[j] * e^{-2*pi*i*j*k/n}
# tw[m] = e^{-2*pi*i*m/n} for m in [0, n/2)
#
# Internal helper fft_rec(n, tw, twstride, x, xstride, y):
#   Computes the DFT of n complex numbers whose logical index i is stored
#   at byte address  x + i*xstride*16  (16 bytes per complex number: two
#   doubles, real part then imaginary part).
#   Twiddle factor for logical index m is at byte address
#   tw + m*twstride*16, and tw[m] = e^{-2*pi*i*m/N} where N is the
#   *original* top-level transform size (twstride tracks this scaling
#   as the recursion descends).
#   Results are written contiguously (16 bytes apart) starting at y.
#
# Calling convention used for fft_rec mirrors the System V AMD64 integer
# argument registers:
#   rdi = n
#   rsi = tw
#   rdx = twstride
#   rcx = x
#   r8  = xstride
#   r9  = y

.text

.globl fft
.type fft, @function
fft:
    # fft(n, tw, x, y)  ->  fft_rec(n, tw, twstride=1, x, xstride=1, y)
    movq %rdx, %r10          # save x (3rd arg of fft)
    movq %rcx, %r11          # save y (4th arg of fft)
    movq %r10, %rcx          # x  -> 4th arg of fft_rec
    movq $1, %rdx             # twstride = 1
    movq $1, %r8              # xstride  = 1
    movq %r11, %r9            # y  -> 6th arg of fft_rec
    jmp fft_rec
.size fft, .-fft

.type fft_rec, @function
fft_rec:
    cmpq $1, %rdi
    jne .Lrecurse

    # Base case: a single complex number, just copy it.
    movupd (%rcx), %xmm0
    movupd %xmm0, (%r9)
    ret

.Lrecurse:
    # Save our live state in callee-saved registers across the two
    # recursive calls. We push 6 registers (48 bytes); combined with the
    # return address already on the stack (rsp%16 == 8 at entry), this
    # keeps rsp%16 == 8, so we add 8 bytes of padding to restore the
    # required 16-byte alignment before each `call`.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $8, %rsp

    movq %rdi, %rbx           # n
    movq %rsi, %r12           # tw
    movq %rdx, %r13           # twstride
    movq %rcx, %r14           # x
    movq %r8,  %r15           # xstride
    movq %r9,  %rbp           # y

    movq %rbx, %rax
    sarq $1, %rax             # half = n/2

    # --- Recurse on even-indexed elements -> y[0 .. half)
    movq %rax, %rdi
    movq %r12, %rsi
    movq %r13, %rdx
    addq %rdx, %rdx
    movq %r14, %rcx
    movq %r15, %r8
    addq %r8, %r8
    movq %rbp, %r9
    call fft_rec

    # --- Recurse on odd-indexed elements -> y[half .. n)
    movq %rax, %rdi
    movq %r12, %rsi
    movq %r13, %rdx
    addq %rdx, %rdx
    movq %r15, %rsi              # tmp: xstride (reuse rsi temporarily is unsafe; use rax carefully)
    # compute x + 1*xstride*16  ==  x + xstride*16
    movq %r15, %rdx
    # rdx is needed for twstride*2 result above; recompute carefully below
    movq %rax, %rdi
    jmp .Lskip_dummy
.Lskip_dummy:
    movq %r14, %rcx
    movq %r15, %r11
    shlq $4, %r11                # xstride*16
    addq %r11, %rcx               # x + xstride*16
    movq %r13, %rdx
    addq %rdx, %rdx                # twstride*2
    movq %r15, %r8
    addq %r8, %r8                   # xstride*2
    movq %rax, %r11
    shlq $4, %r11                    # half*16
    leaq (%rbp, %r11), %r9            # y + half*16
    call fft_rec

    # --- Combine (butterfly) stage.
    xorq %rcx, %rcx                  # k = 0
    movq %rax, %r9
    shlq $4, %r9                     # half*16
    leaq (%rbp, %r9), %r8             # base of second half: y + half
.Lcombine_loop:
    cmpq %rax, %rcx
    jge .Lcombine_done

    movq %rcx, %r10
    shlq $4, %r10
    addq %rbp, %r10                   # &y[k]
    movupd (%r10), %xmm0               # E = y[k]

    movq %rcx, %r11
    shlq $4, %r11
    addq %r8, %r11                     # &y[half+k]
    movupd (%r11), %xmm1                # O = y[half+k]

    movq %rcx, %rdx
    imulq %r13, %rdx                    # k*twstride
    shlq $4, %rdx
    addq %r12, %rdx                      # &tw[k*twstride]
    movupd (%rdx), %xmm2                  # w = tw[k*twstride]

    # Complex multiply w * O -> xmm7 = [real, imag]
    movapd %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3               # [Wr, Wr]
    movapd %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4               # [Wi, Wi]

    movapd %xmm1, %xmm5
    mulpd %xmm3, %xmm5                  # [Wr*Or, Wr*Oi]

    movapd %xmm1, %xmm6
    shufpd $1, %xmm6, %xmm6              # [Oi, Or]
    mulpd %xmm4, %xmm6                   # [Wi*Oi, Wi*Or]

    movapd %xmm5, %xmm7
    subpd %xmm6, %xmm7                   # low lane: Wr*Or - Wi*Oi  (real)
    addpd %xmm6, %xmm5                    # high lane: Wr*Oi + Wi*Or (imag)

    shufpd $2, %xmm5, %xmm7                # xmm7 = [xmm7[0], xmm5[1]] = [real, imag]

    movapd %xmm0, %xmm4
    addpd %xmm7, %xmm4
    movupd %xmm4, (%r10)                    # y[k]      = E + w*O

    movapd %xmm0, %xmm5
    subpd %xmm7, %xmm5
    movupd %xmm5, (%r11)                     # y[half+k] = E - w*O

    incq %rcx
    jmp .Lcombine_loop

.Lcombine_done:
    addq $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size fft_rec, .-fft_rec
