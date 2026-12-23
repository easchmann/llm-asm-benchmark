    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    cmpq $1, %rdi
    jne .Lfft_main
    # n=1: y[0] = x[0]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    jmp .Lfft_done

.Lfft_main:
    movq %rdi, %r13          # n
    movq %rsi, %r12          # tw
    movq %rdx, %r14          # x
    movq %rcx, %r15          # y

    # Copy x to y first (bit-reversal permutation)
    movq %r13, %rax
    shlq $1, %rax            # 2*n
    xorl %ecx, %ecx
.Lcopy_loop:
    cmpq %rax, %rcx
    jge .Lcopy_done
    movsd (%r14,%rcx,8), %xmm0
    movsd %xmm0, (%r15,%rcx,8)
    incq %rcx
    jmp .Lcopy_loop
.Lcopy_done:

    # Perform bit-reversal permutation on y
    xorl %ebx, %ebx          # i = 0
    xorl %eax, %eax          # j = 0
.Lbitrev_loop:
    cmpq %r13, %rax
    jge .Lbitrev_done
    cmpq %rax, %rbx
    je .Lbitrev_no_swap
    # swap y[2*i] and y[2*j] (complex numbers)
    movsd (%r15,%rax,8), %xmm0
    movsd 8(%r15,%rax,8), %xmm1
    movsd (%r15,%rbx,8), %xmm2
    movsd 8(%r15,%rbx,8), %xmm3
    movsd %xmm2, (%r15,%rax,8)
    movsd %xmm3, 8(%r15,%rax,8)
    movsd %xmm0, (%r15,%rbx,8)
    movsd %xmm1, 8(%r15,%rbx,8)
.Lbitrev_no_swap:
    # update j via bit-reversal
    movq %r13, %r10
    shrq $1, %r10            # len = n/2
.Lbitrev_halving:
    movq %r10, %rcx
    xorq %rbx, %rcx
    testq %rcx, %rbx
    jz .Lbitrev_skip
    shrq $1, %r10
    jmp .Lbitrev_halving
.Lbitrev_skip:
    xorq %r10, %rbx
    incq %rax
    jmp .Lbitrev_loop
.Lbitrev_done:

    # Iterative FFT
    movq $1, %rdx            # len = 1
.Louter_loop:
    movq %rdx, %rax
    shlq $1, %rax            # 2*len
    cmpq %r13, %rax
    jg .Lfft_done

    movq %rax, %r8           # r8 = 2*len (group size)
    # number of groups = n / (2*len)
    movq %r13, %rax
    xorl %edx, %edx
    divq %r8
    movq %rax, %r9           # number of groups
    # step in tw array = n / (2*len)
    movq %r9, %r10           # step

    # for each group
    xorl %r11d, %r11d        # group index = 0
.Lgroup_loop:
    cmpq %r9, %r11
    jge .Lgroup_done

    # tw index for this group = group * step (complex index)
    movq %r11, %rax
    imulq %r10, %rax
    shlq $1, %rax            # double offset
    leaq (%r12,%rax,8), %rsi # tw + offset

    # load twiddle factor
    movsd (%rsi), %xmm4      # wr
    movsd 8(%rsi), %xmm5     # wi

    # base = 2 * group * len
    movq %r11, %rax
    shlq $1, %rax            # 2*group
    imulq %rdx, %rax         # * len
    movq %rax, %rbx          # base index (in doubles)

    # for j = 0 to len-1
    xorl %ecx, %ecx          # j = 0
.Lin_group:
    cmpq %rdx, %rcx
    jge .Lin_group_done

    # indices: i = base + j, i_plus_len = i + len
    movq %rbx, %rax
    addq %rcx, %rax          # i
    movq %rax, %rsi
    addq %rdx, %rsi          # i+len

    # load y[i] and y[i+len]
    movsd (%r15,%rax,8), %xmm0   # y[i].re
    movsd 8(%r15,%rax,8), %xmm1  # y[i].im
    movsd (%r15,%rsi,8), %xmm2   # y[i+len].re
    movsd 8(%r15,%rsi,8), %xmm3  # y[i+len].im

    # complex multiply: y[i+len] * w = (a+bi)(c+di) = (ac-bd, ad+bc)
    # where a=y[i+len].re, b=y[i+len].im, c=wr, d=wi
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6       # a*c
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7       # b*d
    subsd %xmm7, %xmm6       # ac-bd (result real)

    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7       # a*d
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8       # b*c
    addsd %xmm8, %xmm7       # ad+bc (result imag)

    # save product to xmm8:xmm9 (re:im)
    movapd %xmm6, %xmm8
    movapd %xmm7, %xmm9

    # y[i] = y[i] + product
    movapd %xmm0, %xmm6
    addsd %xmm8, %xmm6       # y[i].re + product.re
    movapd %xmm1, %xmm7
    addsd %xmm9, %xmm7       # y[i].im + product.im
    movsd %xmm6, (%r15,%rax,8)
    movsd %xmm7, 8(%r15,%rax,8)

    # y[i+len] = y[i] - product
    subsd %xmm8, %xmm0
    subsd %xmm9, %xmm1
    movsd %xmm0, (%r15,%rsi,8)
    movsd %xmm1, 8(%r15,%rsi,8)

    incq %rcx
    jmp .Lin_group
.Lin_group_done:

    incq %r11
    jmp .Lgroup_loop
.Lgroup_done:

    # len = 2*len for next iteration
    movq %r8, %rdx
    jmp .Louter_loop

.Lfft_done:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size fft, .-fft
