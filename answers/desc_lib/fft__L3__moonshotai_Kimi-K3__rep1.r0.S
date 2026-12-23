    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
# Complex numbers are stored as interleaved (real, imag) pairs of doubles.

fft:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vmovdqa .Lmask_lo(%rip), %xmm6   # (-0.0, +0.0): flips sign of low lane
    vmovdqa .Lmask_hi(%rip), %xmm7   # (+0.0, -0.0): flips sign of high lane
    movq %rdi, %r9
    addq %r9, %r9                    # r9 = 2n = number of doubles in x (and y)

    # ---- bit-reversal copy: y[bitrev(i)] = x[i] ----
    xorl %eax, %eax                  # rax = 2*i        (double offset into x)
    xorl %r8d, %r8d                  # r8  = 2*rev(i)   (double offset into y)
.Lcopy:
    vmovupd (%rdx,%rax,8), %xmm0
    vmovupd %xmm0, (%rcx,%r8,8)
    addq $2, %rax
    cmpq %r9, %rax
    jae .Lcopy_done
    movq %rdi, %r10                  # reversed-index increment (doubled units)
.Lcopy_rev:
    testq %r10, %r8
    jz .Lcopy_flip
    xorq %r10, %r8
    shrq $1, %r10
    jmp .Lcopy_rev
.Lcopy_flip:
    xorq %r10, %r8
    jmp .Lcopy
.Lcopy_done:

    cmpq $2, %rdi
    jb .Lret                         # n == 1: nothing more

    # ---- stage len = 2: twiddle factor is always 1 ----
    xorl %eax, %eax
.Llen2:
    vmovupd   (%rcx,%rax,8), %xmm0   # a = y[i]
    vmovupd 16(%rcx,%rax,8), %xmm1   # b = y[i+1]
    vaddpd %xmm1, %xmm0, %xmm2
    vsubpd %xmm1, %xmm0, %xmm3
    vmovupd %xmm2,   (%rcx,%rax,8)
    vmovupd %xmm3, 16(%rcx,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jb .Llen2

    cmpq $4, %rdi
    jb .Lret                         # n == 2: done

    # ---- stage len = 4: twiddle factors are 1 and -i ----
    xorl %eax, %eax
.Llen4:
    vmovupd   (%rcx,%rax,8), %xmm0   # c0
    vmovupd 16(%rcx,%rax,8), %xmm1   # c1
    vmovupd 32(%rcx,%rax,8), %xmm2   # c2
    vmovupd 48(%rcx,%rax,8), %xmm3   # c3
    vpermilpd $1, %xmm3, %xmm4       # (c3i, c3r)
    vxorpd %xmm7, %xmm4, %xmm4       # t = -i*c3 = (c3i, -c3r)
    vaddpd %xmm2, %xmm0, %xmm5       # y0 = c0 + c2
    vsubpd %xmm2, %xmm0, %xmm8       # y2 = c0 - c2
    vaddpd %xmm4, %xmm1, %xmm9       # y1 = c1 + t
    vsubpd %xmm4, %xmm1, %xmm10      # y3 = c1 - t
    vmovupd %xmm5,   (%rcx,%rax,8)
    vmovupd %xmm9, 16(%rcx,%rax,8)
    vmovupd %xmm8, 32(%rcx,%rax,8)
    vmovupd %xmm10,48(%rcx,%rax,8)
    addq $8, %rax
    cmpq %r9, %rax
    jb .Llen4

    # ---- stages len = 8, 16, ..., n ----
    movq $8, %r10                    # r10 = len   (complex count)
    movq %rdi, %r12
    shrq $3, %r12                    # r12 = step = n/len (complex count)
.Lstage:
    cmpq %rdi, %r10
    ja .Lret                         # ran all stages when len > n
    movq %r10, %r11
    shrq $1, %r11                    # r11 = half = len/2
    leaq (%r12,%r12), %rdx           # rdx = 2*step (twiddle stride in doubles)
    xorl %eax, %eax                  # rax = i2 = 2*i (block start, doubles)
.Lblock:
    movq %rax, %r13                  # r13 = offset of a (doubles)
    leaq (%rax,%r10), %r15           # r15 = offset of b = a + half (doubles)
    xorl %r8d, %r8d                  # r8  = j
    xorl %r14d, %r14d                # r14 = 2*j*step (twiddle double index)
.Linner:
    vmovupd (%rsi,%r14,8), %xmm4     # w  = (wr, wi)
    vmovupd (%rcx,%r13,8), %xmm0     # a
    vmovupd (%rcx,%r15,8), %xmm1     # b  = (br, bi)
    vmovddup %xmm1, %xmm2            # (br, br)
    vpermilpd $3, %xmm1, %xmm1       # (bi, bi)
    vpermilpd $1, %xmm4, %xmm5       # (wi, wr)
    vmulpd %xmm4, %xmm2, %xmm2       # (br*wr, br*wi)
    vmulpd %xmm5, %xmm1, %xmm1       # (bi*wi, bi*wr)
    vxorpd %xmm6, %xmm1, %xmm1       # (-bi*wi, bi*wr)
    vaddpd %xmm1, %xmm2, %xmm2       # t = w*b
    vaddpd %xmm2, %xmm0, %xmm3       # a + t
    vsubpd %xmm2, %xmm0, %xmm0       # a - t
    vmovupd %xmm3, (%rcx,%r13,8)
    vmovupd %xmm0, (%rcx,%r15,8)
    addq $2, %r13
    addq $2, %r15
    addq %rdx, %r14
    addq $1, %r8
    cmpq %r11, %r8
    jb .Linner
    leaq (%rax,%r10,2), %rax         # next block: i2 += 2*len
    cmpq %r9, %rax
    jb .Lblock
    addq %r10, %r10                  # len  *= 2
    shrq $1, %r12                    # step /= 2
    jmp .Lstage

.Lret:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size fft, .-fft

    .section .rodata
    .p2align 4
.Lmask_lo:
    .quad 0x8000000000000000
    .quad 0x0000000000000000
.Lmask_hi:
    .quad 0x0000000000000000
    .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
