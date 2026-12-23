    .text
    .globl fft
    .type fft, @function

fft:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    movq %rdi, %r12          # n
    movq %rsi, %r13          # tw
    movq %rdx, %r14          # x
    movq %rcx, %r15          # y

    # Compute bits = ceil(log2(n))
    xorl %eax, %eax
    movq $1, %rbx
.Lbits_loop:
    cmpq %r12, %rbx
    jge .Lbits_done
    incq %rax
    shlq $1, %rbx
    jmp .Lbits_loop
.Lbits_done:
    movq %rax, %rbp          # bits

    # Bit-reversal permutation output to y
    xorq %rcx, %rcx          # i = 0
.Lbitrev_i:
    cmpq %r12, %rcx
    jge .Lbitrev_done

    xorl %edx, %edx          # r = 0
    xorq %r8, %r8            # b = 0
.Lbitrev_b:
    cmpq %rbp, %r8
    jge .Lbitrev_r_done

    movq %rcx, %r9
    movq %r8, %r10
    movq %r9, %rdi
    movq %r10, %rcx
    shrq %cl, %rdi
    andq $1, %rdi
    movq %rbp, %r10
    subq %rcx, %r10
    decq %r10                # bits-1-b
    movq %rdi, %r9
    movq %r10, %rcx
    shlq %cl, %r9
    orq %r9, %rdx

    movq %r8, %r10
    incq %r8
    movq %r10, %rcx
    jmp .Lbitrev_b

.Lbitrev_r_done:
    # y[2*r]   = x[2*i]
    # y[2*r+1] = x[2*i+1]
    movq %rcx, %rax
    shlq $1, %rax
    movsd (%r14,%rax,8), %xmm0
    movsd 8(%r14,%rax,8), %xmm1
    shlq $1, %rdx
    movsd %xmm0, (%r15,%rdx,8)
    movsd %xmm1, 8(%r15,%rdx,8)

    incq %rcx
    jmp .Lbitrev_i
.Lbitrev_done:

    # FFT main loop: len = 2; len <= n; len *= 2
    movq $2, %rcx            # len
.Llen_loop:
    cmpq %r12, %rcx
    jg .Ldone

    movq %rcx, %rax
    shrq $1, %rax            # half = len/2
    movq %r12, %rbx
    xorq %rdx, %rdx
    divq %rcx               # step = n/len

    # s = 0; s < n; s += len
    xorq %r8, %r8            # s = 0
.Ls_loop:
    cmpq %r12, %r8
    jge .Llen_next

    # j = 0; j < half; j++
    xorq %r9, %r9            # j = 0
.Lj_loop:
    cmpq %rax, %r9
    jge .Ls_next

    # Index computation: t = 2*j*step
    movq %r9, %r10
    shlq $1, %r10
    imulq %rbx, %r10         # j*step*2
    leaq (%r13,%r10,8), %r11 # tw + 2*j*step*8

    movsd 0(%r11), %xmm2     # wr
    movsd 8(%r11), %xmm3     # wi

    # a = y + 2*(s+j)
    movq %r8, %r10
    addq %r9, %r10
    shlq $1, %r10
    leaq (%r15,%r10,8), %r10 # a

    # b = a + len
    movq %r10, %r11
    movq %rcx, %rax
    shlq $1, %rax
    addq %rax, %r11          # b = a + len (in elements, but since we multiply by 8, just add len*2*8)

    # tr = wr*b[0] - wi*b[1]
    movsd 0(%r11), %xmm4
    movsd 8(%r11), %xmm5
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4       # tr
    movsd %xmm4, 16(%rsp)

    # ti = wr*b[1] + wi*b[0]
    movsd 8(%r11), %xmm6
    movsd 0(%r11), %xmm7
    mulsd %xmm2, %xmm6
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm6       # ti
    movsd %xmm6, 24(%rsp)

    # Load a values
    movsd 0(%r10), %xmm8
    movsd 8(%r10), %xmm9

    movsd 16(%rsp), %xmm4    # tr
    movsd 24(%rsp), %xmm6    # ti

    # b[0] = a[0] - tr
    movapd %xmm8, %xmm10
    subsd %xmm4, %xmm10
    movsd %xmm10, 0(%r11)

    # b[1] = a[1] - ti
    movapd %xmm9, %xmm11
    subsd %xmm6, %xmm11
    movsd %xmm11, 8(%r11)

    # a[0] = a[0] + tr
    addsd %xmm4, %xmm8
    movsd %xmm8, 0(%r10)

    # a[1] = a[1] + ti
    addsd %xmm6, %xmm9
    movsd %xmm9, 8(%r10)

    incq %r9
    jmp .Lj_loop

.Ls_next:
    addq %rcx, %r8
    jmp .Ls_loop

.Llen_next:
    shlq $1, %rcx
    jmp .Llen_loop

.Ldone:
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size fft, .-fft
