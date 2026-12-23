    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbx              # rbx = tsteps
    movq    %rsi, %rbp              # rbp = n
    movq    %rdx, %r12              # r12 = A base
    movq    %rcx, %r13              # r13 = B base

    # Compute row stride in bytes: n*8
    leaq    (%rbp,%rbp,8), %rax     # rax = 9*n
    subq    %rbp, %rax              # rax = 8*n   (but careful: actually (n*8) = 8n)
    # Better:
    movq    %rbp, %rax
    shlq    $3, %rax                # rax = n*8 (stride)

    movq    %rax, %r14              # r14 = row_stride

    # Compute interior column count: cols = n-2
    leaq    -2(%rbp), %r15          # r15 = cols = n-2

    # If cols <= 0, nothing to do (though n>=3 guaranteed, so cols>=1)

    # Vector loop handles cols >= 4, scalar otherwise.
    # We'll compute vector_count = cols / 4, remainder = cols % 4
    movq    %r15, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                   # rax = vector_cnt, rdx = remainder

    movq    %rax, %r8               # r8 = vector_cnt
    movq    %rdx, %r9               # r9 = remainder

    # Broadcast 0.2 into ymm6 once
    movq    $0x3FC999999999999A, %rax   # double 0.2
    vmovq   %rax, %xmm0
    vbroadcastsd %xmm0, %ymm6

    # Outer tsteps loop
tloop:
    cmpq    $0, %rbx
    jle     done_tsteps

    # ---------- Phase 1: B = f(A) ----------
    # Process rows i = 1 .. n-2
    movq    $1, %r10                # r10 = current row index
    # pointer to A[1][1] = A + (1*n + 1)*8
    movq    %r12, %r11              # r11 = A base
    addq    %r14, %r11              # + row_stride (row 1)
    addq    $8, %r11                # +1 column offset => A[1][1]

    # We'll loop while r10 < n-1
phase1_row_loop:
    cmpq    %rbp, %r10
    jge     phase1_rows_done
    # actually condition: r10 < n-1, so compare with n-1
    leaq    -1(%rbp), %rax
    cmpq    %rax, %r10
    jge     phase1_rows_done

    # Inner vector loop for this row
    # r11 points to A[i][1] (start of interior columns in current row)
    movq    %r8, %rcx               # rcx = vector_cnt
    testq   %rcx, %rcx
    jz      phase1_scalar_only

    # Save row start pointer for later scalar remainder
    movq    %r11, %r15              # save base of interior for current row

phase1_vec_loop:
    # For k=0..vector_cnt-1, process 4 columns starting at current pointer
    # Load operands for columns j, j+1, j+2, j+3 (each vector)
    # Addresses: r11 points to A[i][j] (j = current column)
    # left = A[i][j-1], center = A[i][j], right = A[i][j+1]
    # up = A[i-1][j], down = A[i+1][j]
    # We'll load ymm0..ymm4

    vmovupd -8(%r11), %ymm0        # left (A[i][j-1])
    vmovupd (%r11),  %ymm1         # center
    vmovupd 8(%r11), %ymm2         # right

    # up: A[i-1][j] = r11 - row_stride
    movq    %r11, %rax
    subq    %r14, %rax
    vmovupd (%rax), %ymm3           # up

    # down: A[i+1][j] = r11 + row_stride
    movq    %r11, %rax
    addq    %r14, %rax
    vmovupd (%rax), %ymm4           # down

    # sum = left + center + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5     # *0.2

    # Store to B[i][j] : same row/column, but base B
    # compute B[i][j] address = B + (i*n + j)*8 = r11 - A + B
    # Let's do: r12 (A base) -> r13 (B base)
    # addr = r11 - r12 + r13
    movq    %r11, %rax
    subq    %r12, %rax              # offset from A base
    addq    %r13, %rax              # now points to B[i][j]
    vmovupd %ymm5, (%rax)

    # advance r11 by 4 elements (32 bytes)
    addq    $32, %r11
    decq    %rcx
    jnz     phase1_vec_loop

    # scalar remainder for this row
phase1_scalar_only:
    # r11 currently points to after last vector chunk (or original start if no vec)
    # Number of scalar elements = r9 (remainder)
    movq    %r9, %rcx
    testq   %rcx, %rcx
    jz      phase1_row_done

phase1_scalar_loop:
    # scalar compute: for each column j (single element)
    # address A[i][j] is at r11
    movsd   -8(%r11), %xmm0        # left
    movsd   (%r11), %xmm1           # center
    movsd   8(%r11), %xmm2         # right
    # up
    movq    %r11, %rax
    subq    %r14, %rax
    movsd   (%rax), %xmm3
    # down
    movq    %r11, %rax
    addq    %r14, %rax
    movsd   (%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0           # *0.2

    # store to B
    movq    %r11, %rax
    subq    %r12, %rax
    addq    %r13, %rax
    movsd   %xmm0, (%rax)

    addq    $8, %r11
    decq    %rcx
    jnz     phase1_scalar_loop

phase1_row_done:
    # move to next row : r11 += row_stride (but need to reset to start of row interior)
    # we already have r11 pointing to end of last column processed; but easier:
    # just compute r11 = r12 + (r10+1)*stride + 8
    incq    %r10
    movq    %r12, %r11
    leaq    (%r10,%r10,8), %rax     # this is wrong cause we need *8 not *9
    # simpler: 
    movq    %r10, %rax
    imulq   %rbp, %rax              # i * n
    shlq    $3, %rax                # *8
    addq    %r12, %rax
    addq    $8, %rax                # +1 col
    movq    %rax, %r11
    jmp     phase1_row_loop

phase1_rows_done:
    # ---------- Phase 2: A = f(B) ----------
    # Same logic but source = B, dest = A
    movq    $1, %r10                # row index
    movq    %r13, %r11              # B base
    addq    %r14, %r11              # row 1
    addq    $8, %r11                # B[1][1]

phase2_row_loop:
    leaq    -1(%rbp), %rax
    cmpq    %rax, %r10
    jge     phase2_rows_done

    # vector loop
    movq    %r8, %rcx
    testq   %rcx, %rcx
    jz      phase2_scalar_only

phase2_vec_loop:
    vmovupd -8(%r11), %ymm0        # left (B[i][j-1])
    vmovupd (%r11),  %ymm1         # center
    vmovupd 8(%r11), %ymm2         # right
    movq    %r11, %rax
    subq    %r14, %rax
    vmovupd (%rax), %ymm3           # up
    movq    %r11, %rax
    addq    %r14, %rax
    vmovupd (%rax), %ymm4           # down

    vaddpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm5, %ymm5

    # store to A : addr = B_offset + A_base
    movq    %r11, %rax
    subq    %r13, %rax
    addq    %r12, %rax
    vmovupd %ymm5, (%rax)

    addq    $32, %r11
    decq    %rcx
    jnz     phase2_vec_loop

phase2_scalar_only:
    movq    %r9, %rcx
    testq   %rcx, %rcx
    jz      phase2_row_done

phase2_scalar_loop:
    movsd   -8(%r11), %xmm0
    movsd   (%r11), %xmm1
    movsd   8(%r11), %xmm2
    movq    %r11, %rax
    subq    %r14, %rax
    movsd   (%rax), %xmm3
    movq    %r11, %rax
    addq    %r14, %rax
    movsd   (%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm6, %xmm0

    movq    %r11, %rax
    subq    %r13, %rax
    addq    %r12, %rax
    movsd   %xmm0, (%rax)

    addq    $8, %r11
    decq    %rcx
    jnz     phase2_scalar_loop

phase2_row_done:
    incq    %r10
    movq    %r10, %rax
    imulq   %rbp, %rax
    shlq    $3, %rax
    addq    %r13, %rax
    addq    $8, %rax
    movq    %rax, %r11
    jmp     phase2_row_loop

phase2_rows_done:
    decq    %rbx
    jmp     tloop

done_tsteps:
    # restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
