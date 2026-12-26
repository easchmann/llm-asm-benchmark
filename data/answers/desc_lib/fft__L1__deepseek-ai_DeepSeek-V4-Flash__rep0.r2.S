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

    # Handle n==1 as simple copy
    cmpq $1, %rdi
    jne .Lfft_main
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    jmp .Lfft_done

.Lfft_main:
    movq %rdi, %r13          # r13 = n
    movq %rsi, %r12          # r12 = tw
    movq %rdx, %r14          # r14 = x
    movq %rcx, %r15          # r15 = y

    # Bit-reversal permutation on x
    xorl %ebx, %ebx          # i = 0
    xorl %eax, %eax          # j = 0

.Lbitrev_loop:
    cmpq %r13, %rax
    jge .Lbitrev_done
    cmpq %rax, %rbx
    je .Lbitrev_no_swap
    # swap x[i] and x[j]
    movsd (%r14,%rax,8), %xmm0
    movsd 8(%r14,%rax,8), %xmm1
    movsd (%r14,%rbx,8), %xmm2
    movsd 8(%r14,%rbx,8), %xmm3
    movsd %xmm2, (%r14,%rax,8)
    movsd %xmm3, 8(%r14,%rax,8)
    movsd %xmm0, (%r14,%rbx,8)
    movsd %xmm1, 8(%r14,%rbx,8)
.Lbitrev_no_swap:
    # update j via bit-reversal
    movq %r13, %r10
    shrq $1, %r10           # len = n/2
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

    # Copy bit-reversed x to y
    movq %r13, %r8
    shlq $1, %r8            # 2*n
    xorl %eax, %eax
.Lcopy_loop:
    cmpq %r8, %rax
    jge .Lcopy_done
    movsd (%r14,%rax,8), %xmm0
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .Lcopy_loop
.Lcopy_done:

    # Iterative FFT
    movq $1, %rdx            # len = 1
.Louter_loop:
    movq %rdx, %rax
    shlq $1, %rax            # 2*len
    cmpq %r13, %rax
    jg .Lfft_done

    # group size = 2*len
    movq %rax, %r8           # r8 = 2*len
    # number of groups = n / (2*len)
    movq %r13, %rax
    xorl %edx, %edx
    divq %r8                 # rax = n/(2*len)
    movq %rax, %r9           # r9 = number of groups

    # step in tw array = n/(2*len)
    movq %r9, %r10           # r10 = step

    # for each group
    xorl %r11d, %r11d        # group index = 0
.Lgroup_loop:
    cmpq %r9, %r11
    jge .Lgroup_done

    # tw index for this group: group * step
    movq %r11, %rax
    imulq %r10, %rax
    shlq $1, %rax            # offset in doubles (complex)
    leaq (%r12,%rax,8), %rsi # tw + offset

    # tw value
    movsd (%rsi), %xmm4      # wr
    movsd 8(%rsi), %xmm5     # wi

    # base = 2 * group * len
    movq %r11, %rax
    shlq $1, %rax
    imulq %rdx, %rax
    movq %rax, %rbx          # base index

    # for j = 0 to len-1
    xorl %ecx, %ecx          # j = 0
.Lin_group:
    cmpq %rdx, %rcx
    jge .Lin_group_done

    # i = base + j
    movq %rbx, %rax
    addq %rcx, %rax          # i
    movq %rax, %rsi
    addq %rdx, %rsi          # i+len

    # load y[i], y[i+len]
    movsd (%r15,%rax,8), %xmm0
    movsd 8(%r15,%rax,8), %xmm1
    movsd (%r15,%rsi,8), %xmm2
    movsd 8(%r15,%rsi,8), %xmm3

    # complex multiply: y[i+len] * w
    # ac-bd, ad+bc
    vmulpd %xmm4, %xmm2, %xmm6   # ac
    vmulpd %xmm5, %xmm3, %xmm7   # bd
    vsubpd %xmm7, %xmm6, %xmm6   # ac-bd
    vmulpd %xmm4, %xmm3, %xmm7   # ad
    vmulpd %xmm5, %xmm2, %xmm8   # bc
    vaddpd %xmm8, %xmm7, %xmm7   # ad+bc

    # y[i] = y[i] + w*y[i+len]
    vaddpd %xmm6, %xmm0, %xmm10
    vaddpd %xmm7, %xmm1, %xmm11
    movsd %xmm10, (%r15,%rax,8)
    movsd %xmm11, 8(%r15,%rax,8)

    # y[i+len] = y[i] - w*y[i+len]
    vsubpd %xmm6, %xmm0, %xmm12
    vsubpd %xmm7, %xmm1, %xmm13
    movsd %xmm12, (%r15,%rsi,8)
    movsd %xmm13, 8(%r15,%rsi,8)

    incq %rcx
    jmp .Lin_group
.Lin_group_done:

    incq %r11
    movq %rdx, %rax
    shlq $1, %rax
    movq %rax, %rdx          # len = 2*len for next group
    jmp .Lgroup_loop
.Lgroup_done:

    movq %r8, %rdx           # len = 2*len for next iteration
    shlq $1, %rdx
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
