.text
.globl fft
.type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r15          # n
    mov     %rsi, %r14          # tw
    mov     %rdx, %r13          # x
    mov     %rcx, %r12          # y

    cmp     $1, %r15
    jne     .Lgeneral

    # n == 1: y[0] = x[0]
    movupd  (%r13), %xmm0
    movupd  %xmm0, (%r12)
    jmp     .Ldone

.Lgeneral:
    lea     -1(%r15), %rbx      # mask = n-1  (n is power of 2)
    mov     %r15, %rbp
    shr     $1, %rbp            # half = n/2

    xor     %r8, %r8            # k = 0

.Lk_loop:
    cmp     %r15, %r8
    jge     .Ldone

    xorpd   %xmm0, %xmm0        # acc_re_im = 0,0  (we'll keep as (re, im) pair)
    xor     %r9, %r9            # j = 0

.Lj_loop:
    cmp     %r15, %r9
    jge     .Lj_done

    # idx = (j*k) mod n  == (j*k) & mask
    mov     %r9, %rax
    imul    %r8, %rax
    and     %rbx, %rax          # rax = idx

    # determine w: if idx < half -> tw[idx], else -tw[idx-half]
    mov     %rax, %rdx
    xor     %r10, %r10          # sign flag: 0 = positive, 1 = negate
    cmp     %rbp, %rdx
    jb      .Lw_pos
    sub     %rbp, %rdx
    mov     $1, %r10
.Lw_pos:
    lea     (%rdx,%rdx), %rcx   # 2*idx
    lea     (%r14,%rcx,8), %rax # &tw[idx] (complex -> 2 doubles)
    movupd  (%rax), %xmm1       # xmm1 = (tw_re, tw_im)

    test    %r10, %r10
    jz      .Lw_done
    xorpd   .Lnegmask(%rip), %xmm1
.Lw_done:
    # xmm1 = (w_re, w_im)

    # load x[j]
    lea     (%r9,%r9), %rcx
    lea     (%r13,%rcx,8), %rax
    movupd  (%rax), %xmm2        # xmm2 = (x_re, x_im)

    # complex multiply: (x_re + i x_im) * (w_re + i w_im)
    # result_re = x_re*w_re - x_im*w_im
    # result_im = x_re*w_im + x_im*w_re
    movapd  %xmm2, %xmm3
    unpcklpd %xmm3, %xmm3        # xmm3 = (x_re, x_re)
    movapd  %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4        # xmm4 = (x_im, x_im)

    movapd  %xmm1, %xmm5
    mulpd   %xmm3, %xmm5         # xmm5 = (x_re*w_re, x_re*w_im)

    movapd  %xmm1, %xmm6
    shufpd  $1, %xmm6, %xmm6     # xmm6 = (w_im, w_re)
    mulpd   %xmm4, %xmm6         # xmm6 = (x_im*w_im, x_im*w_re)

    # result_re = xmm5[0] - xmm6[0]; result_im = xmm5[1] + xmm6[1]
    movapd  %xmm6, %xmm7
    xorpd   .Lnegmask_lo(%rip), %xmm7   # negate low element only -> (-x_im*w_im, x_im*w_re)
    addpd   %xmm7, %xmm5                # xmm5 = (re, im)

    addpd   %xmm5, %xmm0

    inc     %r9
    jmp     .Lj_loop

.Lj_done:
    lea     (%r8,%r8), %rcx
    lea     (%r12,%rcx,8), %rax
    movupd  %xmm0, (%rax)

    inc     %r8
    jmp     .Lk_loop

.Ldone:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size fft, .-fft

.section .rodata
.align 16
.Lnegmask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000

.align 16
.Lnegmask_lo:
    .quad   0x8000000000000000
    .quad   0x0000000000000000
