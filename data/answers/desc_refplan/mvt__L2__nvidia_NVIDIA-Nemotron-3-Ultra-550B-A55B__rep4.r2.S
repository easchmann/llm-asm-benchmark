.text
.globl mvt
.type mvt, @function
.align 16
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov %rdi, %rax
    and $~3, %rax          # rax = n & -4 (n_rounded)
    xor %r10, %r10         # i = 0
    # r9 points to current row of A
.outer_loop:
    cmp %r10, %rdi
    jge .done
    vxorpd %ymm2, %ymm2, %ymm2        # clear ymm2 (dot product accumulator)
    vbroadcastsd (%r8,%r10,8), %ymm3  # ymm3 = broadcast(y_2[i])
    vmovsd (%r8,%r10,8), %xmm7        # xmm7 = y_2[i] scalar
    xor %r11, %r11         # j = 0
    cmp %r11, %rax
    jge .scalar_loop
.vector_loop:
    vmovupd (%r9,%r11,8), %ymm4       # load A[i][j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5      # load y_1[j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5        # ymm5 = A * y_1
    vaddpd %ymm5, %ymm2, %ymm2        # ymm2 += ymm5
    vmulpd %ymm3, %ymm4, %ymm4        # ymm4 = A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm5      # load x2[j..j+3]
    vaddpd %ymm4, %ymm5, %ymm5        # ymm5 += ymm4
    vmovupd %ymm5, (%rdx,%r11,8)      # store x2[j..j+3]
    add $4, %r11
    cmp %r11, %rax
    jl .vector_loop
.scalar_loop:
    # reduce ymm2 (4 lanes) to a scalar in xmm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # xmm2 low 64 bits = vector dot product
    vmovsd (%rsi,%r10,8), %xmm5       # load x1[i]
    vaddsd %xmm2, %xmm5, %xmm5        # xmm5 = x1[i] + vector part
    # scalar loop over remaining columns
    cmp %r11, %rdi
    jge .scalar_done
.scalar_loop_body:
    vmovsd (%r9,%r11,8), %xmm8        # A_ij
    vmovsd (%rcx,%r11,8), %xmm9       # y_1_j
    vmulsd %xmm8, %xmm9, %xmm10       # xmm10 = A_ij * y_1_j
    vaddsd %xmm10, %xmm5, %xmm5       # accumulate x1
    vmovsd (%rdx,%r11,8), %xmm10      # load x2_j
    vmulsd %xmm7, %xmm8, %xmm8        # xmm8 = A_ij * y_2[i]
    vaddsd %xmm8, %xmm10, %xmm10      # xmm10 = x2_j + A_ij*y_2[i]
    vmovsd %xmm10, (%rdx,%r11,8)      # store x2_j
    add $1, %r11
    cmp %r11, %rdi
    jl .scalar_loop_body
.scalar_done:
    vmovsd %xmm5, (%rsi,%r10,8)       # store x1[i]
    lea (%r9,%rdi,8), %r9             # advance row pointer by n*8
    inc %r10
    jmp .outer_loop
.done:
    vzeroupper
    ret
.size mvt, .-mvt
