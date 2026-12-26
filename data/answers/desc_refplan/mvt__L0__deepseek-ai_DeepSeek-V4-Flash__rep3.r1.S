.globl mvt
.text

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A (row pointer)
    
    test %rdi, %rdi
    jle .Ldone                  # if n <= 0, return (should not happen, but safe)
    
    # Compute n & -4 (integer multiples of 4)
    mov %rdi, %rax
    and $-4, %rax               # rax = vector count
    
    # Prepare row advance = n * 8
    # Use r13 but save it first
    push %r13
    lea (,%rdi,8), %r13         # r13 = n*8 (bytes to advance A per row)
    xor %r10, %r10              # i = 0
    # r9 already points to A row 0

.Lrow_loop:
    # Check if i == n
    cmp %rdi, %r10
    jge .Ldone_pop

    # ymm2 = 0
    vxorpd %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i]
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Vector part (j = 0 .. rax-1, step 4)
    xor %r11, %r11              # j = 0
    cmp %rax, %r11
    jge .Lscalar                # if no vector iterations

.Lvec_loop:
    # Load A[i][j..j+3] into ymm4
    vmovupd (%r9,%r11,8), %ymm4

    # Multiply and add for x1: ymm2 += A * y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    # For x2: load x2[j..j+3], add A * y_2[i], store back
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    # Advance j by 4
    add $4, %r11
    cmp %rax, %r11
    jl .Lvec_loop

.Lscalar:
    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm2, %xmm4, %xmm2
    vpermilpd $0x01, %xmm2, %xmm4
    vaddpd %xmm2, %xmm4, %xmm1
    vmovq %xmm1, %xmm0
    # Now xmm0 has the sum (only low double)

    # Scalar tail: for ( ; j < n; j++ )
.Lscalar_loop:
    cmp %rdi, %r11
    jge .Lrow_end

    # Load A[i][j]
    movsd (%r9,%r11,8), %xmm4

    # Accumulate x1: sum += A[i][j] * y_1[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1

    # x2[j] += A[i][j] * y_2[i]
    movsd (%rdx,%r11,8), %xmm6
    mulsd %xmm3, %xmm4     # note: xmm3 holds scalar y_2[i] broadcast
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rdx,%r11,8)

    inc %r11
    jmp .Lscalar_loop

.Lrow_end:
    # x1[i] += sum
    movsd (%rsi,%r10,8), %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%rsi,%r10,8)

    # Advance A row pointer by n*8
    add %r13, %r9

    # Increment i
    inc %r10
    jmp .Lrow_loop

.Ldone_pop:
    pop %r13

.Ldone:
    vzeroupper
    ret
