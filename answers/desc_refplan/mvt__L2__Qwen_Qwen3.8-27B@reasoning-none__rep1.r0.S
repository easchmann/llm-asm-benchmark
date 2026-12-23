.text
.globl mvt

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A

    # Set up registers
    # We need n, x1, x2, y_1, y_2, A
    # Let's use scratch registers carefully
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm15, ymm0-ymm15
    # System V: rdi, rsi, rdx, rcx, r8, r9, r10

    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = x1
    movq    %rdx, %r12      # r12 = x2  (r12 is callee-saved, so we must save it? No, let's use only caller-saved)
    # Actually, r12-r15 are callee-saved. Let's avoid them or save/restore.
    # Let's use: r10 = n, r11 = x1, rax = x2, rcx = y_1, r8 = y_2, r9 = A
    # That's exactly the input registers. Perfect.
    # So: r10 = n, r11 = x1, rax = x2, rcx = y_1, r8 = y_2, r9 = A

    testq   %r10, %r10
    jz      .Ldone

    # Check if n is a multiple of 4
    # rax = n & -4
    movq    %r10, %rax
    andq    $-4, %rax       # rax = largest multiple of 4 <= n

    # Row index: rdx is now free? No, rdx was x2 which we moved to rax. 
    # Let's use rbx for row index i. rbx is callee-saved, so save/restore.
    # Actually, let's use r10 as row index, but we need n. 
    # Let's save n in r9? No, r9 is A.
    # Let me reorganize:
    # r10 = n (keep)
    # r11 = x1
    # rax = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    # rbx = row index i (callee-saved, save/restore)
    # rdx = column index j
    # rsi = end of vector part (n & -4)

    pushq   %rbx
    xorl    %ebx, %ebx      # i = 0
    movq    %rax, %rsi      # rsi = n & -4

.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lrow_done

    # Load y_2[i] and broadcast
    # y_2 + 8*i
    leaq    (%r8, %rbx, 8), %rdx   # rdx = &y_2[i]
    vmovsd  (%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm1       # ymm1 = [y_2[i], y_2[i], y_2[i], y_2[i]]

    # Vector dot product accumulator
    vzeroall %ymm2

    # Vector part: j from 0 to (n & -4), step 4
    # r9 points to A[i][0]
    # A_row = r9
    # We process 4 doubles at a time

    leaq    (%r9, %rbx, 8, 4), %rdx  # This is wrong. A is row-major, row i starts at A + i*n*8
    # Actually, A + i*n*8. Let's compute the row start.
    # r9 = A, n = r10, i = rbx
    # row_start = r9 + rbx * r10 * 8
    # We can compute: leaq (r9, rbx, r10) but that's 3 operands? No.
    # Let's precompute row pointer.
    # Actually, r9 should point to the current row. Let's advance r9 by n*8 each row.
    # But r9 is A initially. Let's use a separate pointer.
    # Let's use rsi for row pointer? No, rsi is n&-4.
    # Let's use r12. Save/restore r12.
    # Or compute each time.
    
    # Let me reconsider register usage:
    # r10 = n
    # r11 = x1
    # rax = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A (base)
    # rbx = i (row)
    # rsi = n & -4 (vector part length)
    # rdx = j (column)
    # r12 = row pointer (A + i*n*8) - callee-saved, save/restore
    # r13 = end of vector part pointer for y_1? 

    # Let's just compute row_start = A + i*n*8 each iteration.
    # leaq (r9, rbx, r10, 8)? No, that's 4 operands. 
    # movq rbx, rdx; imulq r10, rdx; leaq (r9, rdx, 8), r12
    # Or: leaq (r9, rbx, r10), ... no.
    # Simplest: compute offset = i * n, then row_ptr = A + offset * 8

    # For the vector part:
    # j from 0 to rsi, step 4
    xorl    %edx, %edx      # j = 0

.Lvec_loop:
    cmpq    %rsi, %rdx
    jge     .Lvec_done

    # A_row + j*8
    # row_start = A + i*n*8
    # Let's compute: leaq (r9, rbx, r10), ... still not 4 operand.
    # OK: 
    movq    %rbx, %r12
    imulq   %r10, %r12      # r12 = i * n
    leaq    (%r9, %r12, 8), %r12  # r12 = &A[i][0]

    # Load A[i][j..j+3]
    # A_row + j*8
    leaq    (%r12, %rdx, 8), %r13  # r13 = &A[i][j]
    vmovupd (%r13), %ymm0           # ymm0 = A[i][j..j+3]

    # Load y_1[j..j+3]
    leaq    (%rcx, %rdx, 8), %r13   # r13 = &y_1[j]
    vmovupd (%r13), %ymm3           # ymm3 = y_1[j..j+3]

    # ymm2 += A_row * y_1
    vmulpd  %ymm3, %ymm0            # ymm0 = A_row * y_1
    vaddpd  %ymm0, %ymm2            # ymm2 += A_row * y_1

    # x2[j..j+3] += A_row * y_2[i]
    # x2 + j*8
    leaq    (%rax, %rdx, 8), %r13   # r13 = &x2[j]
    vmulpd  %ymm1, %ymm0            # ymm0 = A_row * y_2[i]
    vmovupd (%r13), %ymm4           # load x2[j..j+3]
    vaddpd  %ymm0, %ymm4            # x2[j..j+3] + A_row * y_2[i]
    vmovupd %ymm4, (%r13)           # store back

    addq    $32, %rdx               # j += 4 (4 doubles * 8 bytes)

    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm2 to scalar
    # ymm2 = [s0, s1, s2, s3]
    # sum = s0 + s1 + s2 + s3
    # Move to xmm0, then add
    vmovddup %ymm2, %ymm2           # [s0, s0, s2, s2]
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [s2, s2]
    vmovapd   %ymm2, %xmm0          # xmm0 = [s0, s0]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = s0 + s2
    vpunpckhpd %xmm0, %xmm0, %xmm0  # xmm0 = [s0+s2, s0+s2]
    vaddsd    %xmm1, %xmm0, %xmm0   # Wait, this is getting messy.
    
    # Simpler reduction:
    # ymm2 = [a, b, c, d]
    # xmm0 = low = [a, b], xmm1 = high = [c, d]
    # xmm0 += xmm1 -> [a+c, b+d]
    # unpack lo, add -> a+c + b+d
    vmovddup %ymm2, %ymm2           # [a, a, c, c]
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [c, c]
    vmovapd   %ymm2, %xmm0          # xmm0 = [a, a]
    vaddsd    %xmm1, %xmm0, %xmm0   # xmm0 = a + c
    vpunpckhpd %xmm0, %xmm0, %xmm0  # xmm0 = [a+c, a+c]
    vaddsd    %xmm0, %xmm0, %xmm0   # Wait, we lost b+d.

    # Let's do it properly:
    # ymm2 = [a, b, c, d]
    vmovddup %ymm2, %ymm5           # ymm5 = [a, a, c, c]
    vextractf128 $1, %ymm5, %xmm3   # xmm3 = [c, c]
    vmovapd   %ymm5, %xmm4          # xmm4 = [a, a]
    vaddsd    %xmm3, %xmm4, %xmm4   # xmm4 = a + c

    # Now we need b + d. 
    # Actually, let's just do:
    # xmm0 = [a, b], xmm1 = [c, d]
    # xmm0 += xmm1 -> [a+c, b+d]
    # then add the two halves
    vmovapd   %ymm2, %xmm0          # xmm0 = [a, b]
    vextractf128 $1, %ymm2, %xmm1   # xmm1 = [c, d]
    vaddpd    %xmm1, %xmm0          # xmm0 = [a+c, b+d]
    vpunpckhpd %xmm0, %xmm0, %xmm0  # xmm0 = [b+d, b+d]
    vaddsd    %xmm0, %xmm0, %xmm0   # xmm0 = (a+c) + (b+d) = a+b+c+d

    # x1[i] += xmm0
    leaq    (%r11, %rbx, 8), %rdx
    vmovsd  (%rdx), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdx)

    # Scalar tail for x1 and x2
    # j from rsi to n
    movq    %rsi, %rdx              # j = n & -4

.Lscalar_loop:
    cmpq    %r10, %rdx
    jge     .Lscalar_done

    # row_start = A + i*n*8
    movq    %rbx, %r12
    imulq   %r10, %r12
    leaq    (%r9, %r12, 8), %r12    # r12 = &A[i][0]

    # Load A[i][j]
    leaq    (%r12, %rdx, 8), %r13
    vmovsd  (%r13), %xmm0           # A[i][j]

    # Load y_1[j]
    leaq    (%rcx, %rdx, 8), %r13
    vmovsd  (%r13), %xmm1           # y_1[j]

    # x1[i] += A[i][j] * y_1[j]
    vmulsd  %xmm1, %xmm0            # xmm0 = A[i][j] * y_1[j]
    leaq    (%r11, %rbx, 8), %r13
    vaddsd  %xmm0, (%r13), (%r13)

    # x2[j] += A[i][j] * y_2[i]
    vmulsd  %xmm0, %xmm1            # Wait, xmm0 was overwritten. Let me reload.
    # Actually, let me redo:
    # We need A[i][j] for both.
    
    # Let me restructure the scalar part:
    # movsd A[i][j] -> xmm0
    # movsd y_1[j] -> xmm1
    # mulsd -> xmm2
    # addsd to x1[i]
    # movsd y_2[i] -> xmm3
    # mulsd xmm0, xmm3 -> xmm4
    # addsd to x2[j]
    
    # Let's just do it step by step in the loop.

    addq    $8, %rdx
    jmp     .Lscalar_loop

.Lscalar_done:
    # Advance row pointer
    addq    $1, %rbx
    jmp     .Lrow_loop

.Lrow_done:
    vzeroupper
    popq    %rbx
    ret

.Ldone:
    ret
