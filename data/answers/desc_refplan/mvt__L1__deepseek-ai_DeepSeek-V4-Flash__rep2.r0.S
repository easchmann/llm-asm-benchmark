.globl mvt
mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    push %rbx                     # save callee-saved register (we'll use it)
    push %r12                     # save another callee-saved register

    # Compute rax = n & -4  (number of vector iterations * 4)
    mov %rdi, %rax
    and $-4, %rax

    # Initialize row index r10 = 0
    xor %r10, %r10

.Lrow_loop:
    # if i >= n, exit
    cmp %rdi, %r10
    jge .Ldone

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3

    # Clear ymm2 (accumulator for dot product)
    vxorpd %ymm2, %ymm2, %ymm2

    # j = 0, column index
    xor %r11, %r11

    # Vector part: while j < rax, step 4
    cmp %rax, %r11
    jge .Lscalar_part

.Lvector_loop:
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4

    # ymm5 = y_1[j..j+3]
    vmovupd (%rcx,%r11,8), %ymm5

    # ymm4 = A * y_1
    vmulpd %ymm5, %ymm4, %ymm4

    # Accumulate into ymm2
    vaddpd %ymm4, %ymm2, %ymm2

    # For x2: Load x2[j..j+3], multiply by y_2[i] (ymm3) and add
    vmovupd (%rdx,%r11,8), %ymm5
    vmulpd %ymm3, %ymm4, %ymm4     # A * y_2[i] (note: ymm4 currently holds A*y_1, but we need original A*... actually we overwrote earlier, better to recalc)
    # Actually we need to reload A for x2, so use a temporary register
    # Restore A row value: we can reload from memory again
    vmovupd (%r9,%r11,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r11,8)

    # Advance j by 4
    add $4, %r11
    cmp %rax, %r11
    jl .Lvector_loop

.Lscalar_part:
    # Reduce ymm2 to scalar: sum of 4 doubles
    vperm2f128 $1, %ymm2, %ymm2, %ymm4   # high 128 to low
    vaddpd %ymm4, %ymm2, %ymm2
    vshufpd $1, %ymm2, %ymm2, %ymm4     # [1], [0]
    vaddpd %ymm4, %ymm2, %ymm2
    vmovapd %ymm2, %xmm0                # low 64 bits contain the sum
    vmovq %xmm0, %rbx                   # rbx = sum (as double bits)

    # Now scalar tail: j from rax to n-1
    mov %rax, %r11
    cmp %rdi, %r11
    jge .Lupdate_x1

.Lscalar_loop:
    # Load A[i][j]
    movsd (%r9,%r11,8), %xmm0
    mulsd (%rcx,%r11,8), %xmm0         # A*y_1[j]
    addsd %xmm0, %xmm2                  # add to sum (1 double, but we use scalar in xmm2)
    # For x2: x2[j] += A * y_2[i]
    movsd (%r9,%r11,8), %xmm0
    mulsd %xmm3, %xmm0                  # A * y_2[i]
    addsd %xmm0, (%rdx,%r11,8)          # x2[j] += result
    inc %r11
    cmp %rdi, %r11
    jl .Lscalar_loop

.Lupdate_x1:
    # x1[i] += sum (in xmm2 as scalar double)
    movsd %xmm2, %xmm0
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)

    # Advance row pointer by 8*n
    lea (,%rdi,8), %rbx
    add %rbx, %r9

    inc %r10
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    pop %r12
    pop %rbx
    ret
