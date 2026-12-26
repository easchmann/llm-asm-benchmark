# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
#
# y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]   for i = 0..n-1

.globl trmv
.type trmv,@function

trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12

    xorq    %r8, %r8            # r8 = i, loop counter

.Lrow_loop:
    cmpq    %rdi, %r8
    jge     .Lpop_done

    # compute row pointer: L + i*n  (in elements, *8 bytes)
    movq    %r8, %r9
    imulq   %rdi, %r9           # r9 = i*n
    leaq    (%rsi,%r9,8), %r10  # r10 = &L[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator vector
    xorq    %rax, %rax          # j = 0

    leaq    1(%r8), %r11        # r11 = i+1  (number of elements in this row)

    movq    %r11, %r12
    andq    $-4, %r12           # r12 = floor((i+1)/4)*4

.Lcol_loop4:
    cmpq    %r12, %rax
    jge     .Lcol_tail_setup

    vmovupd (%r10,%rax,8), %ymm1      # L[i*n + j .. j+3]
    vmovupd (%rdx,%rax,8), %ymm2      # x[j .. j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .Lcol_loop4

.Lcol_tail_setup:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 low double now holds partial sum

.Lcol_tail:
    cmpq    %r11, %rax
    jge     .Lrow_store

    movsd   (%r10,%rax,8), %xmm1
    movsd   (%rdx,%rax,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lcol_tail

.Lrow_store:
    movsd   %xmm0, (%rcx,%r8,8)
    incq    %r8
    jmp     .Lrow_loop

.Lpop_done:
    popq    %r12

.Ldone:
    vzeroupper
    ret

.size trmv, .-trmv
