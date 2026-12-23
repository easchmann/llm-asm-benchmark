    .text
    .globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push    %r12                # preserve callee-saved register

    # Compute n & -4 for vector length (multiple of 4)
    mov     %rdi, %rax
    and     $-4, %rax           # rax = vector bound

    # Compute row stride in bytes = n * 8 into r12
    lea     (,%rdi,8), %r12     # r12 = n*8

    # Loop over rows: i = 0 ... n-1
    xor     %r10, %r10          # r10 = i

.Lrow_loop:
    cmp     %rdi, %r10
    jge     .Ldone

    # ---- Compute y_2[i] once for this row ----
    vbroadcastsd 0(%r8, %r10, 8), %ymm3   # ymm3 = y_2[i], broadcast

    # ---- Initialize dot product accumulator ----
    vxorps  %ymm2, %ymm2, %ymm2

    # ---- Vector main loop over j ----
    xor     %r11, %r11          # r11 = j
    test    %rax, %rax
    jz      .Lscalar_tail

.Lvec_loop:
    # Load A[i][j..j+3]
    vmovupd 0(%r9, %r11, 8), %ymm4        # ymm4 = A[i][j..j+3]
    # Load y_1[j..j+3]
    vmovupd 0(%rcx, %r11, 8), %ymm5       # ymm5 = y_1[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5           # ymm5 = A*y_1
    vaddpd  %ymm5, %ymm2, %ymm2           # accumulate in ymm2

    # Update x2[j..j+3] += A * y_2[i]
    vmulpd  %ymm4, %ymm3, %ymm5           # ymm5 = A*y_2[i]
    vmovupd 0(%rdx, %r11, 8), %ymm4       # load x2[j..j+3]
    vaddpd  %ymm5, %ymm4, %ymm4           # add
    vmovupd %ymm4, 0(%rdx, %r11, 8)       # store back

    add     $4, %r11
    cmp     %rax, %r11
    jl      .Lvec_loop

.Lscalar_tail:
    # Reduce ymm2 to scalar sum: horizontal add
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovddup %xmm0, %xmm0
    # now xmm0[0] = sum of all 4 lane values

    # ---- Scalar tail j = rax .. n-1 ----
    mov     %rax, %r11
.Lscalar_loop:
    cmp     %rdi, %r11
    jge     .Lrow_done

    # A[i][j]
    movsd   0(%r9, %r11, 8), %xmm1         # xmm1 = A[i][j]
    # y_1[j]
    movsd   0(%rcx, %r11, 8), %xmm4        # xmm4 = y_1[j]
    vmulsd  %xmm1, %xmm4, %xmm4           # xmm4 = A * y_1
    vaddsd  %xmm4, %xmm0, %xmm0           # accumulate sum

    # x2[j] += A[i][j] * y_2[i]
    # y_2[i] is in all lanes of xmm3 (low lane) – reuse xmm3
    vmulsd  %xmm1, %xmm3, %xmm4           # xmm4 = A * y_2[i] (only low lane matters)
    movsd   0(%rdx, %r11, 8), %xmm5        # xmm5 = x2[j]
    vaddsd  %xmm4, %xmm5, %xmm5
    movsd   %xmm5, 0(%rdx, %r11, 8)

    inc     %r11
    jmp     .Lscalar_loop

.Lrow_done:
    # Add sum to x1[i]
    movsd   0(%rsi, %r10, 8), %xmm5
    vaddsd  %xmm0, %xmm5, %xmm5
    movsd   %xmm5, 0(%rsi, %r10, 8)

    # Advance row pointer to next row
    add     %r12, %r9

    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r12
    ret
