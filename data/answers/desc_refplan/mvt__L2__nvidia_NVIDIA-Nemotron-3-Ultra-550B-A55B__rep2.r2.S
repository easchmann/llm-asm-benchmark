.text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    movq    %rdi, %rax                # rax = n
    andq    $-4, %rax                 # rax = n & -4  (vector loop bound in elements)
    xorq    %r10, %r10                # r10 = i = 0

.Louter:
    cmpq    %rdi, %r10                # if i >= n, done
    jge     .Lend

    vxorpd  %ymm2, %ymm2, %ymm2        # clear dot-product accumulator (4 lanes)

    # broadcast y_2[i] into ymm3
    vmovsd  (%r8, %r10, 8), %xmm3      # load y_2[i]
    vbroadcastsd %xmm3, %ymm3          # replicate to all 4 lanes

    xorq    %r11, %r11                # r11 = j = 0 (element index)

.Lvec:
    cmpq    %rax, %r11                # while j < n_vec
    jge     .Lscalar

    # load A[i][j..j+3]
    vmovupd (%r9, %r11, 8), %ymm4

    # ymm2 += A * y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5    # load y_1[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # x2[j..j+3] += A * y_2[i]
    vmovupd (%rdx, %r11, 8), %ymm5    # load x2[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm6       # product = A * y_2[i]
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx, %r11, 8)    # store back

    addq    $4, %r11                  # j += 4
    jmp     .Lvec

.Lscalar:
    # reduce ymm2 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm2, %xmm1      # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm2        # xmm2 = low+high (two doubles)
    vhaddpd %xmm2, %xmm2, %xmm2        # both lanes = sum of all four
    vmovapd %xmm2, %xmm0               # xmm0 = total dot product so far

    cmpq    %rdi, %r11                # while j < n
    jge     .Ladd_to_x1

    # scalar tail for columns rax .. n-1
.Lscalar_loop:
    # sum += A[i][j] * y_1[j]
    movsd   (%r9, %r11, 8), %xmm4
    mulsd   (%rcx, %r11, 8), %xmm4
    addsd   %xmm4, %xmm0

    # x2[j] += A[i][j] * y_2[i]   (y_2[i] is in xmm3)
    movsd   (%r9, %r11, 8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   (%rdx, %r11, 8), %xmm5
    movsd   %xmm5, (%rdx, %r11, 8)

    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lscalar_loop

.Ladd_to_x1:
    # x1[i] += dot product
    addsd   (%rsi, %r10, 8), %xmm0
    movsd   %xmm0, (%rsi, %r10, 8)

    # advance to next row: A += n * 8 bytes
    leaq    (%r9, %rdi, 8), %r9

    incq    %r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
