.text
.globl mvt
.type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n & -4  (vector loop bound in elements)
    xor     r10, r10                # r10 = i = 0

.Louter:
    cmp     r10, rdi                # if i >= n, done
    jge     .Lend

    vxorpd  ymm2, ymm2, ymm2        # clear dot-product accumulator (4 lanes)

    # broadcast y_2[i] into ymm3
    vmovsd  xmm3, [r8 + r10*8]      # load y_2[i]
    vbroadcastsd ymm3, xmm3         # replicate to all 4 lanes

    xor     r11, r11                # r11 = j = 0 (element index)

.Lvec:
    cmp     r11, rax                # while j < n_vec
    jge     .Lscalar

    # load A[i][j..j+3]
    vmovupd ymm4, [r9 + r11*8]

    # ymm2 += A * y_1[j..j+3]
    vmulpd  ymm5, ymm4, [rcx + r11*8]
    vaddpd  ymm2, ymm2, ymm5

    # x2[j..j+3] += A * y_2[i]
    vmulpd  ymm5, ymm4, ymm3
    vaddpd  ymm5, ymm5, [rdx + r11*8]
    vmovupd [rdx + r11*8], ymm5

    add     r11, 4                  # j += 4
    jmp     .Lvec

.Lscalar:
    # reduce ymm2 (4 doubles) to scalar in xmm0
    vextractf128 xmm1, ymm2, 1      # high 128 bits
    vaddpd  xmm2, xmm2, xmm1        # xmm2 = low+high (two doubles)
    vhaddpd xmm2, xmm2, xmm2        # both lanes = sum of all four
    vmovsd  xmm0, xmm2              # xmm0 = total dot product so far

    cmp     r11, rdi                # while j < n
    jge     .Ladd_to_x1

    # scalar tail for columns rax .. n-1
.Lscalar_loop:
    # sum += A[i][j] * y_1[j]
    movsd   xmm4, [r9 + r11*8]
    mulsd   xmm4, [rcx + r11*8]
    addsd   xmm0, xmm4

    # x2[j] += A[i][j] * y_2[i]   (y_2[i] is in xmm3)
    movsd   xmm5, [r9 + r11*8]
    mulsd   xmm5, xmm3
    addsd   xmm5, [rdx + r11*8]
    movsd   [rdx + r11*8], xmm5

    inc     r11
    cmp     r11, rdi
    jl      .Lscalar_loop

.Ladd_to_x1:
    # x1[i] += dot product
    addsd   xmm0, [rsi + r10*8]
    movsd   [rsi + r10*8], xmm0

    # advance to next row: A += n * 8 bytes
    lea     r9, [r9 + rdi*8]

    inc     r10
    jmp     .Louter

.Lend:
    vzeroupper
    ret

.size mvt, .-mvt
