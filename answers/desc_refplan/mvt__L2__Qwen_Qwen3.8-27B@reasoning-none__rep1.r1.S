.text
.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    movq    %rdi, %r10          # r10 = n
    testq   %r10, %r10
    jz      .Lret

    movq    %rsi, %r11          # r11 = x1
    movq    %rdx, %r12          # r12 = x2
    movq    %rcx, %r13          # r13 = y_1
    movq    %r8,  %r14          # r14 = y_2
    # r9 = A, r10 = n

    xorl    %r15d, %r15d        # r15 = i = 0

.Lrow_loop:
    cmpq    %r10, %r15
    jge     .Lrow_done

    # Row pointer: A + i * n * 8
    movq    %r15, %rax
    imulq   %r10, %rax
    leaq    (%r9, %rax, 8), %rbx    # rbx = &A[i][0]

    # Load y_2[i], broadcast to ymm
    leaq    (%r14, %r15, 8), %rcx
    vmovsd  (%rcx), %xmm0
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [y_2[i]] * 4

    # Dot product accumulator
    vzeroall %ymm2

    # Vector part length
    movq    %r10, %rax
    andq    $-4, %rax               # rax = n & ~3
    xorl    %edx, %edx              # rdx = j = 0

.Lvec_loop:
    cmpq    %rax, %rdx
    jge     .Lvec_done

    # Load A[i][j..j+3]
    leaq    (%rbx, %rdx, 8), %r11
    vmovupd (%r11), %ymm3           # ymm3 = A[i][j..j+3]

    # Load y_1[j..j+3]
    leaq    (%r13, %rdx, 8), %r12
    vmovupd (%r12), %ymm4           # ymm4 = y_1[j..j+3]

    # Dot product: ymm2 += A * y_1
    vmulpd  %ymm4, %ymm3            # ymm3 = A * y_1
    vaddpd  %ymm3, %ymm2            # ymm2 += A * y_1

    # x2 update: x2[j..j+3] += A[i][j..j+3] * y_2[i]
    # Reload A since ymm3 was overwritten
    leaq    (%rbx, %rdx, 8), %r11
    vmovupd (%r11), %ymm5           # ymm5 = A[i][j..j+3]
    vmulpd  %ymm1, %ymm5            # ymm5 = A * y_2[i]
    leaq    (%r12, %rdx, 8), %r12   # Wait, r12 was y_1 pointer. Let me use different.
    # Actually, x2 is in r12. Let me be more careful.
    # x2[j..j+3] is at r12 + j*8
    leaq    (%r12, %rdx, 8), %r11
    vmovupd (%r11), %ymm6           # ymm6 = x2[j..j+3]
    vaddpd  %ymm5, %ymm6            # ymm6 += A * y_2[i]
    vmovupd %ymm6, (%r11)           # store back

    addq    $4, %rdx                # j += 4
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm2 [a,b,c,d] to scalar
    vmovapd   %ymm2, %xmm0          # xmm0 = [a, b]
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [c, d]
    vaddpd    %xmm1, %xmm0          # xmm0 = [a+c, b+d]
    # Sum the two elements
    vmovsd    %xmm0, %xmm1
    # Get the second element (index 1) of xmm0
    # Use shufpd or just:
    # xmm0 = [x, y], want x + y
    punpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [y, y]  (wait, 3-operand form needs AVX?)
    # Actually in AT&T with GAS, 3-operand form works for AVX:
    vpermilpd $2, %xmm0, %xmm1      # xmm1 = [y, y]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = x + y

    # x1[i] += dot product
    leaq    (%r11, %r15, 8), %rcx
    vaddsd  %xmm0, (%rcx), (%rcx)

    # Scalar tail
    movq    %rax, %rdx              # j = n & ~3
.Lscalar_loop:
    cmpq    %r10, %rdx
    jge     .Lscalar_done

    # A[i][j]
    leaq    (%rbx, %rdx, 8), %r11
    vmovsd  (%r11), %xmm0           # xmm0 = A[i][j]

    # y_1[j]
    leaq    (%r13, %rdx, 8), %r12
    vmovsd  (%r12), %xmm1           # xmm1 = y_1[j]

    # x1[i] += A[i][j] * y_1[j]
    vmulsd  %xmm1, %xmm0            # xmm0 = A[i][j] * y_1[j]
    leaq    (%r11, %r15, 8), %rcx
    vaddsd  %xmm0, (%rcx), (%rcx)

    # x2[j] += A[i][j] * y_2[i]
    # Load y_2[i]
    leaq    (%r14, %r15, 8), %rcx
    vmovsd  (%rcx), %xmm2           # xmm2 = y_2[i]
    # A[i][j] is in xmm0? No, xmm0 was overwritten. Reload or reuse.
    # Let me reload A[i][j]:
    leaq    (%rbx, %rdx, 8), %r11
    vmovsd  (%r11), %xmm3           # xmm3 = A[i][j]
    vmulsd  %xmm2, %xmm3            # xmm3 = A[i][j] * y_2[i]
    leaq    (%r12, %rdx, 8), %r12   # x2[j]
    vaddsd  %xmm3, (%r12), (%r12)   # x2[j] += A[i][j] * y_2[i]

    addq    $1, %rdx
    jmp     .Lscalar_loop

.Lscalar_done:
    addq    $1, %r15
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    ret

.Lret:
    ret
