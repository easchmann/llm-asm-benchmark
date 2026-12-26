/* call-id: 706348 */
/* x86-64 AT&T syntax, recursive radix-2 decimation-in-time FFT.         */
/*                                                                       */
/* void fft(long n, const double *tw, const double *x, double *y)       */
/*                                                                       */
/* Internal recursive helper:                                           */
/*   fft_rec(n, tw, tw_stride, x, x_stride, y)                          */
/*     rdi = n            (power of two, >=1)                           */
/*     rsi = tw           (pointer to complex twiddle array)            */
/*     rdx = tw_stride    (step between consecutive logical twiddle     */
/*                         entries, in units of complex numbers)        */
/*     rcx = x            (pointer to complex input)                    */
/*     r8  = x_stride     (step between consecutive logical x entries,  */
/*                         in units of complex numbers)                 */
/*     r9  = y            (pointer to complex output, n contiguous      */
/*                         complex numbers, i.e. stride 1)              */
/*                                                                       */
/* Recurrence:                                                          */
/*   n == 1: y[0] = x[0]                                                */
/*   n  > 1: h = n/2                                                    */
/*     e = fft_rec(h, tw, 2*tw_stride, x,            2*x_stride)        */
/*     o = fft_rec(h, tw, 2*tw_stride, x+x_stride,   2*x_stride)        */
/*     for k in [0,h):                                                  */
/*        t          = tw[k*tw_stride] * o[k]                           */
/*        y[k]       = e[k] + t                                         */
/*        y[k+h]     = e[k] - t                                         */
/*                                                                       */
/* Complex multiply (a+bi)*(c+di) = (ac-bd) + (ad+bc)i                   */
*/

    .text
    .globl fft
    .type fft, @function
    .globl fft_rec
    .type fft_rec, @function

# ---------------------------------------------------------------------------
# void fft(long n, const double *tw, const double *x, double *y)
# Just forwards to fft_rec with stride 1 for tw and x.
# ---------------------------------------------------------------------------
fft:
    # rdi=n, rsi=tw, rdx=x, rcx=y   (note: incoming SysV order differs from fft_rec)
    # fft_rec wants: rdi=n, rsi=tw, rdx=tw_stride, rcx=x, r8=x_stride, r9=y
    mov %rcx, %r9        # y
    mov %rdx, %rcx        # x
    mov $1, %rdx          # tw_stride = 1
    mov $1, %r8            # x_stride = 1
    jmp fft_rec
    .size fft, .-fft

# ---------------------------------------------------------------------------
# fft_rec: see header above.
# Uses callee-saved regs rbx, rbp, r12-r15 across its own two recursive calls,
# which is safe because SysV requires callees to preserve them.
# ---------------------------------------------------------------------------
fft_rec:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # 6 pushes (48 bytes) + return address (8 bytes) => rsp % 16 == 0 at entry of body.

    cmp $1, %rdi
    jne .Lgeneral

    # ---- base case: n == 1 ----
    movups (%rcx), %xmm0
    movups %xmm0, (%r9)
    jmp .Ldone

.Lgeneral:
    # n >= 2, h = n/2
    mov %rdi, %r10
    sar $1, %r10            # r10 = h

    # Save the six logical parameters we need to keep across recursive calls
    # into callee-saved registers:
    mov %rsi, %r12          # tw
    mov %rdx, %r13          # tw_stride
    mov %rcx, %r14          # x
    mov %r8,  %r15          # x_stride
    mov %r9,  %rbx          # y
    mov %r10, %rbp          # h

    # Allocate stack space for buffers e[h] and o[h] (each h complex numbers,
    # 16 bytes per complex number) => total 32*h bytes. This is a multiple
    # of 16 since h is an integer (h*32 is always 16-aligned... actually we
    # need total 32*h to keep 16-byte alignment: 32*h is a multiple of 32,
    # hence a multiple of 16). Good, no extra padding needed.
    mov %rbp, %rax
    shl $5, %rax             # rax = 32*h
    sub %rax, %rsp
    mov %rsp, %r11            # r11 = e buffer base (h complex numbers)
    mov %rbp, %rax
    shl $4, %rax              # rax = 16*h
    lea (%r11, %rax), %r9      # reuse r9 temporarily: o buffer base = e_base + 16*h
    # Save o buffer base in a register that survives calls: push it is simplest.
    push %r9                   # save o-buffer base on stack (also keeps alignment: one push=8 bytes... )
    # NOTE: pushing 8 bytes breaks 16-byte alignment (we were aligned, now off by 8).
    # Compensate by also pushing r11 (e-buffer base) - but we can recompute r11 from rsp
    # after further pushes since e buffer is still pointed to by (adjusted) rsp base... 
    # Simplify: store both e_base and o_base in reserved stack slots we allocate explicitly
    # as part of the frame, instead of using push, to keep alignment easy.
    pop %r9                     # undo the push; redo allocation properly below.

    # Redo: allocate extra 16 bytes for saving e_base/o_base/h/y pointers safely.
    # (We already subtracted 32*h from rsp above for the e/o buffers themselves.)
    sub $16, %rsp
    mov %r11, (%rsp)            # save e_base
    mov %r9,  8(%rsp)           # save o_base  (o_base = e_base + 16*h, computed above into r9)

    # ---- recursive call for even part ----
    mov %rbp, %rdi              # n = h
    mov %r12, %rsi               # tw
    mov %r13, %rdx
    shl $1, %rdx                  # tw_stride*2
    mov %r14, %rcx                # x
    mov %r15, %r8
    shl $1, %r8                    # x_stride*2
    mov (%rsp), %r9                 # y = e_base
    call fft_rec

    # ---- recursive call for odd part ----
    mov %rbp, %rdi
    mov %r12, %rsi
    mov %r13, %rdx
    shl $1, %rdx
    mov %r15, %rax
    shl $4, %rax                    # x_stride*16 bytes
    lea (%r14, %rax), %rcx            # x + x_stride (in elements) -> byte offset x_stride*16
    mov %r15, %r8
    shl $1, %r8
    mov 8(%rsp), %r9                   # y = o_base
    call fft_rec

    # ---- combine ----
    mov (%rsp), %r11              # e_base
    mov 8(%rsp), %r14               # reuse r14 for o_base (x no longer needed)
    xor %rcx, %rcx                   # k = 0
    mov %r12, %r9                     # tw pointer (restore, was clobbered by calls? no, r12 is
                                       # callee-saved, preserved by callee. keep using r12 directly)
.Lcombine_loop:
    cmp %rbp, %rcx
    jge .Lcombine_done

    # load tw[k*tw_stride]  (complex: two doubles)
    mov %rcx, %rax
    imul %r13, %rax           # rax = k * tw_stride   (tw_stride in r13)
    shl $4, %rax                # *16 bytes per complex
    movups (%r12, %rax), %xmm0   # xmm0 = {tw_re, tw_im}

    # load o[k]
    mov %rcx, %rax
    shl $4, %rax
    movups (%r14, %rax), %xmm1    # xmm1 = {o_re, o_im}

    # complex multiply: t = tw * o
    # t_re = tw_re*o_re - tw_im*o_im
    # t_im = tw_re*o_im + tw_im*o_re
    movapd %xmm0, %xmm2
    unpcklpd %xmm0, %xmm0          # xmm0 = {tw_re, tw_re}
    unpckhpd %xmm2, %xmm2           # xmm2 = {tw_im, tw_im}
    movapd %xmm1, %xmm3
    shufpd $1, %xmm1, %xmm3          # xmm3 = {o_im, o_re}

    mulpd %xmm0, %xmm1                # xmm1 = {tw_re*o_re, tw_re*o_im}
    mulpd %xmm2, %xmm3                 # xmm3 = {tw_im*o_im, tw_im*o_re}

    # t_re = xmm1.lo - xmm3.lo ; t_im = xmm1.hi + xmm3.hi
    movapd %xmm1, %xmm4
    subsd %xmm3, %xmm4                 # xmm4.lo = t_re  (only low lane valid)
    # for high lane (t_im) we need addition instead of subtraction;
    # do it with separate scalar ops to be safe and simple:
    movsd %xmm1, %xmm5                 # xmm5 = tw_re*o_re (low)
    # Extract high lanes via movhlps / unpckhpd into scalar position
    movhlps %xmm1, %xmm6                # xmm6.lo = tw_re*o_im
    movhlps %xmm3, %xmm7                 # xmm7.lo = tw_im*o_re
    movsd %xmm3, %xmm8                    # xmm8 = tw_im*o_im (low)   -- note: AVX reg xmm8 fine with SSE? use movapd init
    # t_re = xmm5 - xmm8
    subsd %xmm8, %xmm5                     # xmm5 = t_re
    # t_im = xmm6 + xmm7
    addsd %xmm7, %xmm6                      # xmm6 = t_im

    # combine into xmm9 = {t_re, t_im}
    movsd %xmm5, %xmm9
    unpcklpd %xmm6, %xmm9                    # xmm9 = {t_re, t_im}

    # load e[k]
    mov %rcx, %rax
    shl $4, %rax
    movups (%r11, %rax), %xmm10                # xmm10 = {e_re, e_im}

    movapd %xmm10, %xmm11
    addpd %xmm9, %xmm11                           # xmm11 = e + t  -> y[k]
    movapd %xmm10, %xmm12
    subpd %xmm9, %xmm12                            # xmm12 = e - t  -> y[k+h]

    # store y[k] and y[k+h]
    mov %rcx, %rax
    shl $4, %rax
    movups %xmm11, (%rbx, %rax)

    mov %rcx, %rax
    add %rbp, %rax
    shl $4, %rax
    movups %xmm12, (%rbx, %rax)

    inc %rcx
    jmp .Lcombine_loop

.Lcombine_done:
    mov %rbp, %rax
    shl $5, %rax                 # 32*h  (buffer size)
    add $16, %rax                 # + 16 for saved e_base/o_base slots
    add %rax, %rsp

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size fft_rec, .-fft_rec
