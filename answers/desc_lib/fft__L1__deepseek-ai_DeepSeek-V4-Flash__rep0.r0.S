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

    # Handle n==1 as a simple copy
    cmpq $1, %rdi
    jne .Lfft_main
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    jmp .Lfft_done

.Lfft_main:
    # Save original n
    movq %rdi, %r13          # r13 = n

    # Bit-reversal permutation
    leaq -16(%rsp), %rsp     # stack for temporary storage
    movq %r13, %r14          # r14 = n
    xorl %ebx, %ebx          # i = 0
    xorl %eax, %eax          # j = 0

.Lbitrev_loop:
    cmpq %r14, %rax
    jge .Lbitrev_done
    # swap x[i] and x[j] (complex)
    movsd (%rdx,%rax,8), %xmm0
    movsd 8(%rdx,%rax,8), %xmm1
    movsd (%rdx,%rbx,8), %xmm2
    movsd 8(%rdx,%rbx,8), %xmm3
    movsd %xmm2, (%rdx,%rax,8)
    movsd %xmm3, 8(%rdx,%rax,8)
    movsd %xmm0, (%rdx,%rbx,8)
    movsd %xmm1, 8(%rdx,%rbx,8)
    # swap y[i] and y[j] (they are initially undefined but we'll use them for output)
    movsd (%rcx,%rax,8), %xmm0
    movsd 8(%rcx,%rax,8), %xmm1
    movsd (%rcx,%rbx,8), %xmm2
    movsd 8(%rcx,%rbx,8), %xmm3
    movsd %xmm2, (%rcx,%rax,8)
    movsd %xmm3, 8(%rcx,%rax,8)
    movsd %xmm0, (%rcx,%rbx,8)
    movsd %xmm1, 8(%rcx,%rbx,8)
    # update j
    movq %r13, %r10          # m = n
.Lbitrev_halving:
    shrq $1, %r10
    testq %r10, %rbx
    jnz .Lbitrev_skip
    movq %r10, %rbx
    jmp .Lbitrev_update_done
.Lbitrev_skip:
    xorq %r10, %rbx
    jmp .Lbitrev_halving
.Lbitrev_update_done:
    incq %rax
    jmp .Lbitrev_loop
.Lbitrev_done:

    # Copy bit-reversed x to y for processing
    movq %r13, %rax
    shlq $3, %rax
    leaq (%rdx,%rax), %r12   # end of x data
    movq %rdx, %rsi_save
    movq %rcx, %rdi_save

    # We'll operate on y directly for FFT (since y initially undefined, we can use it)
    # For simplicity, copy x to y first
    movq %r13, %rcx_save
    movq %r13, %r11
    shlq $1, %r11
    xorl %eax, %eax
.Lcopy_loop:
    cmpq %r11, %rax
    jge .Lcopy_done
    movsd (%rdx,%rax,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    incq %rax
    jmp .Lcopy_loop
.Lcopy_done:

    # Radix-2 iterative FFT
    movq $1, %rdx            # len = 1
.Louter_loop:
    movq %rdx, %rax
    shlq $1, %rax            # 2*len
    cmpq %r13, %rax
    jg .Lfft_done

    # compute step = n/(2*len)
    movq %r13, %r8
    shrq $1, %r8
    movq %r8, %r9
    xorl %r10d, %r10d        # group = 0
.Lgroup_loop:
    movq %r10, %r11
    movq %r11, %r15          # offset group
    xorl %ebx, %ebx          # j = 0
.Lin_group:
    movq %rbx, %rax
    addq %r15, %rax          # i = group*2*len + j
    # index1 = i, index2 = i + len
    movq %rax, %r12
    addq %rdx, %r12          # i+len

    # w = tw[group * (n/(2*len))]
    movq %r8, %rax
    imulq %r10, %rax         # group * step
    leaq (%rsi,%rax,8), %rsi_tmp
    movsd (%rsi_tmp), %xmm4
    movsd 8(%rsi_tmp), %xmm5

    # Load x[i], x[i+len]
    movsd (%rcx,%rax,8), %xmm0
    movsd 8(%rcx,%rax,8), %xmm1
    movsd (%rcx,%r12,8), %xmm2
    movsd 8(%rcx,%r12,8), %xmm3

    # complex multiply x[i+len] * w
    # (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
    # a=xmm2, b=xmm3, c=xmm4, d=xmm5
    vmulpd %xmm4, %xmm2, %xmm6    # ac
    vmulpd %xmm5, %xmm3, %xmm7    # bd
    vsubpd %xmm7, %xmm6, %xmm6    # ac-bd real
    vmulpd %xmm5, %xmm2, %xmm7    # ad
    vmulpd %xmm4, %xmm3, %xmm8    # bc
    vaddpd %xmm8, %xmm7, %xmm7    # ad+bc imag

    # x[i] - w*x[i+len] -> store to temp, then add to y[i]
    vsubpd %xmm6, %xmm0, %xmm8    # real
    vsubpd %xmm7, %xmm1, %xmm9    # imag

    # y[i] = x[i] + w*x[i+len]
    vaddpd %xmm6, %xmm0, %xmm10
    vaddpd %xmm7, %xmm1, %xmm11
    movsd %xmm10, (%rcx,%rax,8)
    movsd %xmm11, 8(%rcx,%rax,8)

    # y[i+len] = x[i] - w*x[i+len]
    movsd %xmm8, (%rcx,%r12,8)
    movsd %xmm9, 8(%rcx,%r12,8)

    incq %rbx
    cmpq %rdx, %rbx
    jl .Lin_group

    incq %r10
    # group count = (n)/(2*len)
    movq %r13, %r9
    shrq %r9              # n/2
    shrq %r10_shift       # Actually compute properly below
    # We'll compute group limit as n/(2*len)
    movq %r13, %r9
    shrq $1, %r9
    xorl %r10d, %r10d
    movq %r9, %r14_tmp
    movq %rdx, %r9
    shlq $1, %r9
    movq %r13, %r8
    xorl %edx, %edx
    divq %r9               # rdx = 0, rax = n/(2*len)
    movq %rax, %r10_lim
    cmpq %r10_lim, %r10
    jl .Lgroup_loop

    # len *= 2
    movq %rdx, %r9_save
    shlq $1, %rdx
    jmp .Louter_loop

.Lfft_done:
    addq $16, %rsp         # free temp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size fft, .-fft
