    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # If n == 1, just copy the single complex number
    cmp     $1, %rdi
    jne     .Lfft_not_one
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    jmp     .Lfft_done

.Lfft_not_one:
    # n = rdi (loop length)
    # tw = rsi, x = rdx, y = rcx

    # Step 1: Bit-reversal permutation of input into y
    xor     %r8d, %r8d        # j = 0
    xor     %r9d, %r9d        # k = 0
.Lbitrev:
    # copy x[j] -> y[k]
    movsd   (%rdx,%r9,8), %xmm0
    movsd   8(%rdx,%r9,8), %xmm1
    movsd   %xmm0, (%rcx,%r8,8)
    movsd   %xmm1, 8(%rcx,%r8,8)

    # next j, k
    inc     %r9
    mov     %rdi, %rax
    bsr     %rax, %rax        # floor(log2(n))
    mov     $1, %r10
    shl     %cl, %r10         # 2^bit = n (but use loop)
    # Standard bit-reversal loop: m = n/2; while (k >= m) { k -= m; m /= 2; } if (k < m) { k += m; }
    mov     %rdi, %r11
    shr     $1, %r11          # m = n/2
.Lbitrev_inner:
    cmp     %r11, %r8
    jb      .Lbitrev_done
    sub     %r11, %r8
    shr     $1, %r11
    jnz     .Lbitrev_inner
.Lbitrev_done:
    add     %r11, %r8

    cmp     %rdi, %r9
    jl      .Lbitrev

    # Step 2: Iterative FFT butterflies
    # len = 2
    mov     $2, %r12          # len = 2
.Louter:
    cmp     %rdi, %r12
    jg      .Lfft_done

    # step = len/2
    mov     %r12, %r13
    shr     $1, %r13

    # twiddle index offset = n / len
    mov     %rdi, %rax
    xor     %edx, %edx
    div     %r12              # rax = n/len

    # For each start i = 0, step = len, ...
    xor     %r14, %r14        # i = 0
.Louter_start:
    cmp     %rdi, %r14
    jge     .Louter_next_len

    # For each j in [0, step)
    xor     %r15, %r15        # j = 0
.Linner:
    cmp     %r13, %r15
    jge     .Linner_done

    # Compute indices:
    # base = i + j
    # tw_idx = j * (n/len)   (but in complex units: j * n/len, as raw double offset)
    # u = y[base], v = y[base + step] * tw[tw_idx]

    mov     %r14, %rax
    add     %r15, %rax        # base = i + j
    mov     %rax, %rbx
    shl     $3, %rbx          # byte offset for real part (double)
    mov     %rbx, %r10        # save base byte offset

    # u_re = y[base]
    movsd   (%rcx,%rbx), %xmm0
    # u_im = y[base+1]
    movsd   8(%rcx,%rbx), %xmm1

    # load twiddle: tw[ tw_idx ] where tw_idx_real = j*(n/len) * 8
    mov     %r15, %rax
    imul    %rax, %rax        # square? no, need tw = j*(n/len)
    mov     %r15, %rcx_      # use scratch
    # We'll do proper:
    mov     %r15, %rcx_save
    mov     %rcx, %r11        # save y pointer
    mov     %r15, %rax
    imul    %rdx, %rax        # rax = j * (n/len)   [rdx still holds n/len? we overwrote?]
    # Actually we need to store n/len into a reg. Let's fix:
    # Use r8 as free now?  r8 is bitrev loop var, not needed here. Save r8.
    push    %r8
    push    %r9
    mov     %rdi, %r8
    xor     %edx, %edx
    div     %r12              # rax = n/len, rdx = 0
    mov     %rax, %r9         # r9 = n/len
    pop     %r9
    pop     %r8
    # Better: we need to recalc properly; let's just do:
    # compute tw_idx = j * (n/len)
    mov     %r15, %rax
    imul    %r9, %rax         # rax = j * (n/len)
    shl     $4, %rax          # complex: *16 bytes per complex (2 doubles)
    # load tw: tw[m] has re at tw[m*2], im at tw[m*2+1]
    # m = rax/16  but we already multiplied by 16, so now rax is byte offset
    movsd   (%rsi,%rax), %xmm2   # tw_re
    movsd   8(%rsi,%rax), %xmm3   # tw_im

    # v = y[base+step] * tw
    mov     %rbx, %rax
    add     %r13, %rax
    shl     $3, %rax          # because rbx was already *8? actually rbx is byte offset, so base+step is add r13*8
    # let's recompute correctly:
    mov     %r10, %rax        # base byte offset (real part)
    mov     %r13, %rcx2       # step
    shl     $3, %rcx2
    add     %rcx2, %rax       # now points to real part of y[base+step]
    movsd   (%rcx,%rax), %xmm4    # y_re2
    movsd   8(%rcx,%rax), %xmm5    # y_im2

    # multiply complex: xmm4 + i*xmm5  *  xmm2 + i*xmm3
    # real = re*re - im*im, imag = re*im + im*re
    movsd   %xmm4, %xmm6
    mulsd   %xmm2, %xmm6      # re*re_tw
    movsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7      # im*im_tw
    subsd   %xmm7, %xmm6      # real part of product
    movsd   %xmm4, %xmm8
    mulsd   %xmm3, %xmm8      # re*im_tw
    movsd   %xmm5, %xmm9
    mulsd   %xmm2, %xmm9      # im*re_tw
    addsd   %xmm9, %xmm8      # imag part of product

    # now compute u±v:
    # u_re = xmm0, u_im = xmm1
    # w_re = xmm6, w_im = xmm8
    # y[base] = u + v
    movsd   %xmm0, %xmm10
    addsd   %xmm6, %xmm10
    movsd   %xmm1, %xmm11
    addsd   %xmm8, %xmm11
    # store to y[base]
    mov     %r10, %rax
    movsd   %xmm10, (%rcx,%rax)
    movsd   %xmm11, 8(%rcx,%rax)

    # y[base+step] = u - v
    movsd   %xmm0, %xmm10
    subsd   %xmm6, %xmm10
    movsd   %xmm1, %xmm11
    subsd   %xmm8, %xmm11
    mov     %r10, %rax
    mov     %r13, %rcx2
    shl     $3, %rcx2
    add     %rcx2, %rax
    movsd   %xmm10, (%rcx,%rax)
    movsd   %xmm11, 8(%rcx,%rax)

    inc     %r15
    jmp     .Linner

.Linner_done:
    # i += len
    add     %r12, %r14
    jmp     .Louter_start

.Louter_next_len:
    # len <<= 1
    shl     $1, %r12
    jmp     .Louter

.Lfft_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   fft, .-fft
