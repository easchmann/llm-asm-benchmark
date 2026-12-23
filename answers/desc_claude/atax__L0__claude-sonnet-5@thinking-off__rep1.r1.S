# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

.globl atax
.text
.type atax, @function

atax:
    pushq   %r12

    # zero y[0..n-1]
    xorq    %rax, %rax
    xorpd   %xmm0, %xmm0
.zero_y_loop:
    cmpq    %rsi, %rax
    jge     .zero_y_done
    movsd   %xmm0, (%r8, %rax, 8)
    incq    %rax
    jmp     .zero_y_loop
.zero_y_done:

    xorq    %r10, %r10        # i = 0
.i_loop:
    cmpq    %rdi, %r10
    jge     .i_done

    # compute tmp[i] = sum_j A[i*n+j]*x[j]
    movq    %r10, %rax
    imulq   %rsi, %rax        # rax = i*n
    leaq    (%rdx, %rax, 8), %r11   # r11 = &A[i*n]

    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq    %rax, %rax           # j = 0

    movq    %rsi, %r12
    andq    $-4, %r12            # n rounded down to multiple of 4

.j_loop1_vec:
    cmpq    %r12, %rax
    jge     .j_loop1_scalar_start
    vmovupd (%r11, %rax, 8), %ymm2
    vmovupd (%rcx, %rax, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rax
    jmp     .j_loop1_vec

.j_loop1_scalar_start:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, %xmm1, %xmm4   # xmm4 = partial sum (scalar)

.j_loop1_scalar:
    cmpq    %rsi, %rax
    jge     .j_loop1_done
    movsd   (%r11, %rax, 8), %xmm2
    movsd   (%rcx, %rax, 8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    incq    %rax
    jmp     .j_loop1_scalar

.j_loop1_done:
    movsd   %xmm4, (%r9, %r10, 8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm5 for vector loop
    vbroadcastsd (%r9, %r10, 8), %ymm5
    movsd   (%r9, %r10, 8), %xmm6    # scalar copy for tail

    xorq    %rax, %rax               # j = 0
.j_loop2_vec:
    cmpq    %r12, %rax
    jge     .j_loop2_scalar
    vmovupd (%r11, %rax, 8), %ymm2       # A[i*n+j .. +3]
    vmulpd  %ymm2, %ymm5, %ymm2          # A * tmp[i]
    vmovupd (%r8, %rax, 8), %ymm3        # y[j..j+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8, %rax, 8)
    addq    $4, %rax
    jmp     .j_loop2_vec

.j_loop2_scalar:
    cmpq    %rsi, %rax
    jge     .j_loop2_done
    movsd   (%r11, %rax, 8), %xmm2
    mulsd   %xmm6, %xmm2
    movsd   (%r8, %rax, 8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8, %rax, 8)
    incq    %rax
    jmp     .j_loop2_scalar

.j_loop2_done:
    incq    %r10
    jmp     .i_loop

.i_done:
    popq    %r12
    vzeroupper
    ret

.size atax, .-atax
