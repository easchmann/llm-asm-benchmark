# void fft(long n, const double *tw, const double *x, double *y)
#
# Recursive radix-2 decimation-in-time FFT.
#
# Internal helper:
#   fft_rec(n, tw, tw_stride_log2, x, x_stride, y)
#     n            : size of this sub-transform (power of 2)
#     tw           : base pointer to the ORIGINAL twiddle array (for full N)
#     tw_mul       : multiplier such that twiddle index m for this level
#                    corresponds to original array index (m * tw_mul)
#     x            : pointer to first element of this sub-transform's input
#     x_stride     : stride (in complex numbers, i.e. *16 bytes) between
#                    consecutive logical elements of this sub-transform
#     y            : output pointer (contiguous, n complex numbers)
#
# Registers used (SysV):
#   rdi = n
#   rsi = tw base
#   rdx = tw_mul
#   rcx = x
#   r8  = x_stride (in complex numbers)
#   r9  = y
#
# We implement iteratively via recursion using the stack to hold
# parameters across calls, following SysV calling convention for
# our own internal calls.

.text
.globl fft
.type fft, @function

fft:
    # void fft(long n, const double *tw, const double *x, double *y)
    # rdi = n, rsi = tw, rdx = x, rcx = y
    # Call fft_rec(n, tw, tw_mul=1, x, x_stride=1, y)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp        # align stack (5 pushes above = 40 bytes, +8 = 48, plus ret addr 8 = 56; need 16-align before call)

    movq %rdi, %r9        # n
    movq %rsi, %r10       # tw
    movq %rdx, %r11       # x
    movq %rcx, %r12       # y

    movq %r9, %rdi        # n
    movq %r10, %rsi        # tw
    movq $1, %rdx          # tw_mul = 1
    movq %r11, %rcx         # x
    movq $1, %r8           # x_stride = 1
    movq %r12, %r9          # y
    call fft_rec

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size fft, .-fft

# fft_rec(n, tw, tw_mul, x, x_stride, y)
#   rdi = n
#   rsi = tw
#   rdx = tw_mul
#   rcx = x
#   r8  = x_stride
#   r9  = y
.type fft_rec, @function
fft_rec:
    cmpq $1, %rdi
    jne .Lrec_general

    # Base case: n == 1, just copy x[0] (complex) to y[0]
    movq (%rcx), %rax
    movq %rax, (%r9)
    movq 8(%rcx), %rax
    movq %rax, 8(%r9)
    ret

.Lrec_general:
    # Save all params we need across calls.
    # Stack frame layout (after pushes), we need to preserve:
    #   n, tw, tw_mul, x, x_stride, y  (callee-saved regs for our use)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $40, %rsp     # local scratch: half_n (8), extra padding to keep 16-align
    # Stack: 6 pushes (48 bytes) + 40 = 88; + return addr 8 = 96 -> 16-aligned. Good.

    movq %rdi, %rbx      # n
    movq %rsi, %r12      # tw
    movq %rdx, %r13      # tw_mul
    movq %rcx, %r14      # x
    movq %r8,  %r15      # x_stride
    movq %r9,  %rbp      # y

    movq %rbx, %rax
    sarq $1, %rax
    movq %rax, 0(%rsp)   # half_n

    # --- Recurse on even part: fft_rec(half_n, tw, tw_mul*2, x, x_stride*2, y) ---
    movq 0(%rsp), %rdi
    movq %r12, %rsi
    movq %r13, %rdx
    shlq $1, %rdx
    movq %r14, %rcx
    movq %r15, %r8
    shlq $1, %r8
    movq %rbp, %r9
    call fft_rec

    # --- Recurse on odd part: fft_rec(half_n, tw, tw_mul*2, x + x_stride*16bytes, x_stride*2, y + half_n*16bytes) ---
    movq 0(%rsp), %rdi
    movq %r12, %rsi
    movq %r13, %rdx
    shlq $1, %rdx
    # x_odd = x + x_stride * 16 (x_stride counts complex numbers, each 16 bytes)
    movq %r15, %rax
    shlq $4, %rax
    addq %r14, %rax
    movq %rax, %rcx
    movq %r15, %r8
    shlq $1, %r8
    # y_odd = y + half_n * 16
    movq 0(%rsp), %rax
    shlq $4, %rax
    addq %rbp, %rax
    movq %rax, %r9
    call fft_rec

    # Now combine: y[0..half_n-1] holds E(k) for even part,
    #              y[half_n..n-1] holds O(k) for odd part.
    # For k in [0, half_n):
    #   t = tw[(k * tw_mul) ... ] (complex, index = k*tw_mul into original tw array)
    #   butterfly:
    #     a = y[k]
    #     b = y[k+half_n]
    #     bt = b * tw_val
    #     y[k]          = a + bt
    #     y[k+half_n]   = a - bt
    #
    # tw array holds n_full/2 complex numbers (real part at 2*m, imag at 2*m+1
    # of the double array pointed to by tw, where tw here is rsi/%r12,
    # the ORIGINAL base pointer passed into the top-level fft call).
    # Twiddle index for position k at this level is: idx = k * tw_mul
    # tw complex number idx is at tw[2*idx] (real), tw[2*idx+1] (imag).

    movq 0(%rsp), %r10      # half_n
    xorq %r11, %r11         # k = 0

.Lcombine_loop:
    cmpq %r10, %r11
    jge .Lcombine_done

    # compute address of y[k] and y[k+half_n]
    movq %r11, %rax
    shlq $4, %rax            # k * 16
    addq %rbp, %rax
    movq %rax, %rdx          # &y[k]

    movq %r11, %rax
    addq %r10, %rax          # k + half_n
    shlq $4, %rax
    addq %rbp, %rax
    movq %rax, %rcx          # &y[k+half_n]

    # compute twiddle index = k * tw_mul
    movq %r11, %rax
    imulq %r13, %rax         # idx
    shlq $4, %rax            # idx * 16 bytes (each tw complex = 2 doubles = 16 bytes)
    addq %r12, %rax          # &tw[idx] (base tw array, original)
    movq %rax, %r9           # twiddle pointer

    # load b = y[k+half_n] : b_re = (%rcx), b_im = 8(%rcx)
    movsd (%rcx), %xmm0      # b_re
    movsd 8(%rcx), %xmm1     # b_im

    # load twiddle: t_re = (%r9), t_im = 8(%r9)
    movsd (%r9), %xmm2       # t_re
    movsd 8(%r9), %xmm3      # t_im

    # complex multiply: bt_re = b_re*t_re - b_im*t_im
    #                    bt_im = b_re*t_im + b_im*t_re
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4       # xmm4 = b_re*t_re
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5       # xmm5 = b_im*t_im
    subsd %xmm5, %xmm4       # xmm4 = bt_re

    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6       # xmm6 = b_re*t_im
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7       # xmm7 = b_im*t_re
    addsd %xmm7, %xmm6       # xmm6 = bt_im

    # load a = y[k]
    movsd (%rdx), %xmm8      # a_re
    movsd 8(%rdx), %xmm9     # a_im

    # y[k] = a + bt
    movsd %xmm8, %xmm10
    addsd %xmm4, %xmm10      # re
    movsd %xmm9, %xmm11
    addsd %xmm6, %xmm11      # im
    movsd %xmm10, (%rdx)
    movsd %xmm11, 8(%rdx)

    # y[k+half_n] = a - bt
    movsd %xmm8, %xmm12
    subsd %xmm4, %xmm12      # re
    movsd %xmm9, %xmm13
    subsd %xmm6, %xmm13      # im
    movsd %xmm12, (%rcx)
    movsd %xmm13, 8(%rcx)

    incq %r11
    jmp .Lcombine_loop

.Lcombine_done:
    addq $40, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size fft_rec, .-fft_rec
