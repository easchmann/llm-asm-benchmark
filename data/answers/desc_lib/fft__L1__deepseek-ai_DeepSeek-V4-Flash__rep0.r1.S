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
    movq %rdi, %r13          # r13 = n

    # Bit-reversal permutation (swap x[i] and x[rev])
    leaq -16(%rsp), %rsp     # stack space for locals
    xorl %ebx, %ebx          # i = 0
    xorl %eax, %eax          # j = 0

.Lbitrev_loop:
    cmpq %r13, %rax
    jge .Lbitrev_done
    # swap x[i] and x[j]
    movsd (%rdx,%rax,8), %xmm0
    movsd 8(%rdx,%rax,8), %xmm1
    movsd (%rdx,%rbx,8), %xmm2
    movsd 8(%rdx,%rbx,8), %xmm3
    movsd %xmm2, (%rdx,%rax,8)
    movsd %xmm3, 8(%rdx,%rax,8)
    movsd %xmm0, (%rdx,%rbx,8)
    movsd %xmm1, 8(%rdx,%rbx,8)
    # swap y[i] and y[j]
    movsd (%rcx,%rax,8), %xmm0
    movsd 8(%rcx,%rax,8), %xmm1
    movsd (%rcx,%rbx,8), %xmm2
    movsd 8(%rcx,%rbx,8), %xmm3
    movsd %xmm2, (%rcx,%rax,8)
    movsd %xmm3, 8(%rcx,%rax,8)
    movsd %xmm0, (%rcx,%rbx,8)
    movsd %xmm1, 8(%rcx,%rbx,8)
    # update j
    movq %r13, %r10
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

    # Copy bit-reversed x to y (since we will only output to y)
    movq %r13, %r11
    shlq $1, %r11           # 2*n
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

    # compute group limit = n/(2*len)
    movq %r13, %r8
    xorl %edx, %edx
    movq %rax, %r9          # r9 = 2*len
    movq %r13, %rax
    divq %r9                # rax = n/(2*len)
    movq %rax, %r14         # r14 = group limit

    # step = n/(2*len)  (index offset into tw)
    movq %r14, %r15         # r15 = step

    xorl %r10d, %r10d       # group = 0
.Lgroup_loop:
    cmpq %r14, %r10
    jge .Lgroup_done

    movq %r13, %r9
    shrq $1, %r9
    # offset for tw: group * step
    movq %r10, %rax
    imulq %r15, %rax        # group * step
    leaq (%rsi,%rax,8), %r11 # tw + 2*offset (complex)
    movsd (%r11), %xmm4
    movsd 8(%r11), %xmm5

    # compute base index for this group
    movq %r10, %rax
    shlq $1, %rax           # 2*group
    imulq %rdx, %rax        # (2*group)*len  [but len is in rdx, we'll use r12]
    # Actually use r12 as current len (we save it in r12)
    movq %rdx, %r12         # r12 = len (current size)
    imulq %r12, %rax        # group_start = 2*group*len
    movq %rax, %r13         # use r13 as group_start (we saved n elsewhere)
    # restore r13 = n
    movq %rdi, %r13
    # We'll recompute start using group and len:
    movq %r10, %rax
    shlq $1, %rax
    imulq %r12, %rax        # group_start = 2*group*len
    movq %rax, %r8          # r8 = group_start

    xorl %ebx, %ebx         # j = 0
.Lin_group:
    cmpq %r12, %rbx
    jge .Lin_group_done

    movq %rbx, %rax
    addq %r8, %rax          # i = group_start + j
    movq %rax, %r9
    addq %r12, %r9          # i+len

    # load x[i]
    movsd (%rcx,%rax,8), %xmm0
    movsd 8(%rcx,%rax,8), %xmm1
    # load x[i+len]
    movsd (%rcx,%r9,8), %xmm2
    movsd 8(%rcx,%r9,8), %xmm3

    # complex multiply x[i+len] * w  (a+bi)*(c+di) = (ac-bd)+(ad+bc)i
    vmulpd %xmm4, %xmm2, %xmm6   # ac
    vmulpd %xmm5, %xmm3, %xmm7   # bd
    vsubpd %xmm7, %xmm6, %xmm6   # ac-bd (real)
    vmulpd %xmm5, %xmm2, %xmm7   # ad
    vmulpd %xmm4, %xmm3, %xmm8   # bc
    vaddpd %xmm8, %xmm7, %xmm7   # ad+bc (imag)

    # y[i] = x[i] + w*x[i+len]
    vaddpd %xmm6, %xmm0, %xmm10
    vaddpd %xmm7, %xmm1, %xmm11
    movsd %xmm10, (%rcx,%rax,8)
    movsd %xmm11, 8(%rcx,%rax,8)

    # y[i+len] = x[i] - w*x[i+len]
    vsubpd %xmm6, %xmm0, %xmm12
    vsubpd %xmm7, %xmm1, %xmm13
    movsd %xmm12, (%rcx,%r9,8)
    movsd %xmm13, 8(%rcx,%r9,8)

    incq %rbx
    jmp .Lin_group
.Lin_group_done:

    incq %r10
    jmp .Lgroup_loop
.Lgroup_done:

    # len *= 2
    movq %r12, %rdx
    shlq $1, %rdx
    jmp .Louter_loop

.Lfft_done:
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size fft, .-fft
