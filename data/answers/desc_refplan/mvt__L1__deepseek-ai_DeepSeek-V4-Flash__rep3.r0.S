    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Ensure n is in rdi, x1 in rsi, x2 in rdx,
    # y_1 in rcx, y_2 in r8, A in r9
    # Save original n for later use (stored in r12, but this is caller-saved).
    # We must preserve r12? Actually, System V says r12 is callee-saved.
    # Let's use rbp (also callee-saved) or just push rbx if needed.
    # Since the plan says only caller-saved, but we need a backup of n.
    # We can use r10 and r11 which are caller-saved, but r10 is used as i,
    # r11 as j. To be safe, we'll push rbx (callee-saved) and use it for n.
    pushq %rbx
    movq %rdi, %rbx          # rbx = n
  
    # Check if n is zero? Not needed because n >= 1.

    # r10 = i = 0
    xorl %r10d, %r10d        # i = 0

.Lrow_loop:
    cmpq %rbx, %r10          # i < n ?
    jae .Ldone

    # Prepare for row i
    # We'll advance row pointer r9 as we go.
    # r9 currently points to A + i*n in outer iteration? Actually we'll
    # update r9 at the end of each iteration.

    # Step 1: clear ymm2, broadcast y_2[i] into ymm3
    vxorps %ymm2, %ymm2, %ymm2
    vbroadcastsd (%r8, %r10, 8), %ymm3   # y_2[i]

    # Step 2: vector part
    movq %rbx, %rax
    andq $-4, %rax           # rax = n & ~3 (floor to multiple of 4)
    xorl %r11d, %r11d        # j = 0

.Lvec_loop:
    cmpq %rax, %r11          # j < rax ?
    jae .Lvec_done

    # Load A[i][j..j+3] (from r9 + 8*j)
    vmovupd (%r9, %r11, 8), %ymm4    # A[i][j..j+3]
    # Load y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5       # A * y_1
    vaddpd %ymm5, %ymm2, %ymm2       # accumulate

    # x2[j..j+3] += A * y_2[i] (broadcast)
    vmulpd %ymm3, %ymm4, %ymm5       # A * y_2[i]
    vmovupd (%rdx, %r11, 8), %ymm4
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx, %r11, 8)

    addq $4, %r11
    jmp .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar sum
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovsd %xmm2, %xmm0       # sum in xmm0 (lower 64-bit)

    # Scalar part for tail columns j = rax ... n-1
.Lscalar_loop:
    cmpq %rbx, %r11          # j < n ?
    jae .Lscalar_done

    # Load A[i][j]
    movsd (%r9, %r11, 8), %xmm4
    # sum += A * y_1[j]
    movsd (%rcx, %r11, 8), %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm0

    # x2[j] += A * y_2[i]
    movsd (%r9, %r11, 8), %xmm4
    mulsd %xmm3, %xmm4       # A * y_2[i] (broadcast in xmm3 low)
    addsd (%rdx, %r11, 8), %xmm4
    movsd %xmm4, (%rdx, %r11, 8)

    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    # x1[i] += sum
    addsd (%rsi, %r10, 8), %xmm0
    movsd %xmm0, (%rsi, %r10, 8)

    # Advance row pointer by 8*n
    imulq $8, %rbx, %rax
    addq %rax, %r9

    incq %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %rbx
    ret
    .size mvt, .-mvt
