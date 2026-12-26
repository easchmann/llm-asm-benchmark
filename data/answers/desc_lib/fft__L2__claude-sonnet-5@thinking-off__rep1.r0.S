# fft.S
# void fft(long n, const double *tw, const double *x, double *y)
# x86-64 Linux, SysV ABI, AT&T syntax, GAS
#
# Implements a recursive radix-2 decimation-in-time FFT.
#
# Internal helper:
#   fft_rec(n, tw, tw_stride, x, x_stride, y)
#     n          : number of complex points for this sub-problem (power of 2)
#     tw         : base pointer into the twiddle table for the top-level
#                  problem (always the original tw pointer passed by caller)
#     tw_stride  : element stride (in twiddle entries) used to access
#                  twiddle factor m as tw[m * tw_stride]
#     x          : pointer to the first complex sample of this sub-problem
#     x_stride   : stride (in complex-number units, i.e. in units of
#                  16 bytes) between consecutive logical samples of x
#                  for this sub-problem
#     y          : output pointer (contiguous n complex numbers)
#
# Recurrence:
#   fft_rec(n, tw, tws, x, xs, y):
#     if n == 1: y[0] = x[0]; return
#     fft_rec(n/2, tw, 2*tws, x,         2*xs, y)            # even part -> y[0 .. n/2)
#     fft_rec(n/2, tw, 2*tws, x + xs,    2*xs, y + n/2)      # odd  part -> y[n/2 .. n)
#     for k in [0, n/2):
#         E = y[k]
#         O = y[k + n/2]
#         T = tw[k*tws] * O          (complex multiply)
#         y[k]       = E + T
#         y[k + n/2] = E - T
#
# Registers used for the recursive helper (SysV ABI preserved across our
# own calls since we save/restore callee-saved regs we use):
#   rdi = n
#   rsi = tw base pointer
#   rdx = tw_stride
#   rcx = x pointer
#   r8  = x_stride (in complex units)
#   r9  = y pointer
#
# Complex numbers are 16 bytes (2 doubles): real at offset 0, imag at offset 8.

    .text
    .globl fft
    .type fft, @function

# ---------------------------------------------------------------------
# fft_rec: recursive worker
# ---------------------------------------------------------------------
    .type fft_rec, @function
fft_rec:
    # rdi = n, rsi = tw, rdx = tw_stride, rcx = x, r8 = x_stride, r9 = y
    cmpq    $1, %rdi
    jne     .Lrec_general

    # Base case: n == 1 -> y[0] = x[0] (copy 16 bytes)
    movupd  (%rcx), %xmm0
    movupd  %xmm0, (%r9)
    ret

.Lrec_general:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    # Need to keep: n (rdi), tw (rsi), tw_stride (rdx), x (rcx),
    # x_stride (r8), y (r9) across two recursive calls.
    # Save them in callee-saved registers.
    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = tw
    movq    %rdx, %r13      # r13 = tw_stride
    movq    %rcx, %r14      # r14 = x
    movq    %r8,  %r15      # r15 = x_stride
    movq    %r9,  %rbp      # rbp = y

    movq    %rbx, %rax
    sarq    $1, %rax        # rax = n/2
    movq    %rax, %r9       # keep n/2 handy in r9 (not used by callee-saved set below)
    push    %r9              # save n/2 on stack (we need it after calls too)

    # --- even part: fft_rec(n/2, tw, 2*tws, x, 2*xs, y) ---
    movq    %rax, %rdi       # n/2
    movq    %r12, %rsi       # tw
    movq    %r13, %rdx
    addq    %rdx, %rdx       # tw_stride * 2
    movq    %r14, %rcx       # x
    movq    %r15, %r8
    addq    %r8, %r8         # x_stride * 2
    movq    %rbp, %r9        # y
    call    fft_rec

    pop     %r9               # restore n/2 into r9
    push    %r9               # keep it saved again for later use

    # --- odd part: fft_rec(n/2, tw, 2*tws, x + xs, 2*xs, y + n/2) ---
    # compute x + xs*16 (xs in complex units -> *16 bytes)
    movq    %r15, %rax
    shlq    $4, %rax         # xs * 16
    leaq    (%r14, %rax), %rcx   # x + xs*16

    movq    (%rsp), %rax     # n/2
    movq    %rax, %rdi
    movq    %r12, %rsi
    movq    %r13, %rdx
    addq    %rdx, %rdx
    movq    %r15, %r8
    addq    %r8, %r8
    # y + n/2 complex numbers -> y + (n/2)*16
    movq    %rax, %r9
    shlq    $4, %r9
    addq    %rbp, %r9
    call    fft_rec

    pop     %rax              # n/2 (also number of butterfly iterations)
    # rax = n/2 now

    # --- combine step ---
    # for k in [0, n/2):
    #   E = y[k], O = y[k+n/2], T = tw[k*tws]*O
    #   y[k] = E+T, y[k+n/2] = E-T
    #
    # We need:
    #   y base = rbp
    #   half = rax (n/2), also used for pointer offset of second half (in complex units *16)
    #   tw base = r12, tw_stride = r13
    xorq    %rcx, %rcx        # k = 0
    movq    %rax, %r8         # r8 = n/2 (loop bound), will decrement
    # pointer to y[k]       -> r9
    # pointer to y[k+n/2]   -> r10 = r9 + (n/2)*16
    movq    %rax, %r11
    shlq    $4, %r11          # r11 = (n/2)*16  (byte offset to second half)

    movq    %rbp, %r9         # r9 = &y[0]
    leaq    (%rbp, %r11), %r10  # r10 = &y[n/2]

    xorq    %rdx, %rdx        # tw index m = 0 (in twiddle-units, will multiply by stride)

.Lcombine_loop:
    cmpq    %rax, %rcx
    jge     .Lcombine_done

    # load E = *(r9) as xmm0 (real, imag)
    movupd  (%r9), %xmm0
    # load O = *(r10) as xmm1
    movupd  (%r10), %xmm1

    # compute twiddle pointer: tw + (k * tw_stride) * 16
    movq    %rcx, %rsi
    imulq   %r13, %rsi        # k * tw_stride
    shlq    $4, %rsi          # *16 bytes
    leaq    (%r12, %rsi), %rsi # pointer to tw entry
    movupd  (%rsi), %xmm2     # xmm2 = [twr, twi]

    # complex multiply T = tw * O
    # tw = (twr, twi) in xmm2 (low=twr, high=twi)
    # O  = (or, oi)  in xmm1  (low=or, high=oi)
    # T.real = twr*or - twi*oi
    # T.imag = twr*oi + twi*or
    movapd  %xmm2, %xmm3      # xmm3 = tw
    movapd  %xmm1, %xmm4      # xmm4 = O

    # broadcast twr into xmm5, twi into xmm6
    movddup %xmm3, %xmm5      # xmm5 = [twr, twr]
    unpckhpd %xmm3, %xmm3     # xmm3 = [twi, twi]  (high->both)
    movapd  %xmm3, %xmm6      # xmm6 = [twi, twi]

    # xmm7 = O swapped = [oi, or]
    movapd  %xmm4, %xmm7
    shufpd  $1, %xmm7, %xmm7  # swap lanes -> [oi, or]

    mulpd   %xmm5, %xmm4      # xmm4 = [twr*or, twr*oi]
    mulpd   %xmm6, %xmm7      # xmm7 = [twi*oi, twi*or]

    # real = xmm4.low - xmm7.low ; imag = xmm4.high + xmm7.high
    movapd  %xmm4, %xmm8
    subsd   %xmm7, %xmm8      # xmm8.low = real part (only low lane valid)

    movapd  %xmm4, %xmm9
    # need high lanes: shuffle to put high into low for add
    # xmm4 high = twr*oi, xmm7 high = twi*or
    movapd  %xmm4, %xmm10
    unpckhpd %xmm4, %xmm10     # xmm10 = [twr*oi, twr*oi]
    movapd  %xmm7, %xmm11
    unpckhpd %xmm7, %xmm11     # xmm11 = [twi*or, twi*or]
    addsd   %xmm11, %xmm10     # xmm10.low = imag part

    # Build T = [real, imag] into xmm12
    movsd   %xmm8, %xmm12
    movsd   %xmm10, %xmm13
    unpcklpd %xmm13, %xmm12    # xmm12 = [real, imag]

    # y[k] = E + T ; y[k+n/2] = E - T
    movapd  %xmm0, %xmm14
    addpd   %xmm12, %xmm14     # E + T
    movapd  %xmm0, %xmm15
    subpd   %xmm12, %xmm15     # E - T

    movupd  %xmm14, (%r9)
    movupd  %xmm15, (%r10)

    addq    $16, %r9
    addq    $16, %r10
    incq    %rcx
    jmp     .Lcombine_loop

.Lcombine_done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft_rec, . - fft_rec

# ---------------------------------------------------------------------
# fft: exported entry point
#   void fft(long n, const double *tw, const double *x, double *y)
# ---------------------------------------------------------------------
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    # call fft_rec(n, tw, tw_stride=1, x, x_stride=1, y)
    movq    %rcx, %r8        # will become x_stride param position mismatch; fix below
    # We need args in order: rdi=n, rsi=tw, rdx=tw_stride, rcx=x, r8=x_stride, r9=y
    movq    %rdx, %r10       # save x
    movq    %rcx, %r11       # save y
    movq    %rdi, %rdi       # n unchanged
    movq    %rsi, %rsi       # tw unchanged
    movq    $1, %rdx         # tw_stride = 1
    movq    %r10, %rcx       # x
    movq    $1, %r8          # x_stride = 1
    movq    %r11, %r9        # y
    jmp     fft_rec

    .size fft, . - fft
