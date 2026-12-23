# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V ABI:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[j] += sum_i A[i][j] * y_2[i]

    .text
    .globl mvt
    .type mvt, @function

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Check if n == 0
    testq   %rdi, %rdi
    jle     .Ldone

    # Save registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save input arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %r10           # r10 = y_2
    movq    %r9, %r11           # r11 = A

    # Outer loop: i from 0 to n-1
    xorq    %rax, %rax          # rax = i = 0

.Louter_loop:
    # Check if i >= n
    cmpq    %r12, %rax
    jge     .Lafter_outer

    # Compute row_ptr = A + i * n * 8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%r11, %rcx, 8), %rcx   # rcx = &A[i][0]

    # Part 1: Compute dot product of row with y_1, add to x1[i]
    # dot = sum_j A[i][j] * y_1[j]
    vmovapd %ymm0, %ymm0       # zero ymm0 (we'll use it as accumulator)
    # Actually, pxor is for integer. Let's use vmovapd with zero.
    # Better: vpxor for zeroing
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0

    # j = 0
    xorq    %rdx, %rdx         # rdx = j

    # n is in r12
    # Full blocks of 4
    movq    %r12, %rsi
    shrq    $2, %rsi           # rsi = n / 4
    testq   %rsi, %rsi
    je      .Ldot_remainder

.Ldot_block:
    vmovapd (%rcx, %rdx, 8), %ymm1   # ymm1 = row[j..j+3]
    vmovapd (%r15, %rdx, 8), %ymm2   # ymm2 = y_1[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    addq    $32, %rdx               # j += 4
    decq    %rsi
    jne     .Ldot_block

.Ldot_remainder:
    # Handle remainder (0-3 elements)
    movq    %r12, %rsi
    andq    $3, %rsi               # rsi = n % 4
    testq   %rsi, %rsi
    je      .Ldot_done

.Ldot_rem:
    vmovsd  (%rcx, %rdx, 8), %xmm1  # xmm1 = row[j]
    vmulsd  (%r15, %rdx, 8), %xmm1  # xmm1 *= y_1[j]
    vaddsd  %xmm1, %xmm0, %xmm0     # lower of ymm0 += xmm1
    incq    %rdx
    decq    %rsi
    jne     .Ldot_rem

.Ldot_done:
    # Sum up the 4 components of ymm0
    # ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %ymm1   # ymm1 = [d2, d3, -, -] (lower 128 = d2,d3)
    vaddpd    %ymm1, %ymm0, %ymm0   # ymm0 lower = [d0+d2, d1+d3]
    
    # Now ymm0 lower 128 = [s0, s1] where s0=d0+d2, s1=d1+d3
    # We need s0+s1
    vshufpd   $5, %xmm0, %xmm0, %xmm0   # xmm0 = [s1, s0]
    vaddpd    %xmm0, %xmm0, %xmm0        # xmm0 = [s0+s1, s1+s0]

    # x1[i] += dot
    leaq    (%r13, %rax, 8), %rbp
    vaddsd  (%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)

    # Part 2: x2[j] += row[j] * y_2[i] for all j
    # Load y_2[i]
    leaq    (%r10, %rax, 8), %rbp   # rbp = &y_2[i]
    vmovsd  (%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = [y2i, y2i, y2i, y2i]

    # j = 0
    xorq    %rdx, %rdx         # rdx = j = 0

    # Full blocks of 4
    movq    %r12, %rsi
    shrq    $2, %rsi           # rsi = n / 4
    testq   %rsi, %rsi
    je      .Lx2_remainder

.Lx2_block:
    vmovapd (%rcx, %rdx, 8), %ymm2   # ymm2 = row[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2     # ymm2 = row[j..j+3] * y2i
    vaddpd  (%r14, %rdx, 8), %ymm2, %ymm2  # ymm2 += x2[j..j+3]
    vmovapd %ymm2, (%r14, %rdx, 8)  # x2[j..j+3] = ymm2
    addq    $32, %rdx
    decq    %rsi
    jne     .Lx2_block

.Lx2_remainder:
    movq    %r12, %rsi
    andq    $3, %rsi
    testq   %rsi, %rsi
    je      .Lnext_outer

.Lx2_rem:
    vmovsd  (%rcx, %rdx, 8), %xmm2   # xmm2 = row[j]
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 *= y2i
    vaddsd  (%r14, %rdx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %rdx, 8)
    incq    %rdx
    decq    %rsi
    jne     .Lx2_rem

.Lnext_outer:
    incq    %rax
    jmp     .Louter_loop

.Lafter_outer:
    # Restore registers
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Ldone:
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %r10
    popq    %r11
    ret

    .size mvt, .-mvt
