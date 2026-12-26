    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V calling convention:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha (double)
    #   rcx = A (pointer)
    #   r8  = B (pointer)
    #
    # Compute B = alpha * (A^T) * B
    # A is m x m unit lower triangular (row-major)
    # B is m x n (row-major), overwritten in-place
    #
    # (A^T)[i][k] = A[k][i], which is:
    #   1 if k == i (diagonal)
    #   A[k][i] if k > i (lower triangle of A)
    #   0 if k < i
    #
    # So: B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # where A[i][i] = 1.
    #
    # We process row i of B at a time. Since we need B[k][j] for k >= i,
    # and we overwrite B[i][j] after computing it, processing i from 0 to m-1
    # is safe: when computing row i, rows i through m-1 of B are still original.
    #
    # For fixed i:
    #   acc[j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    #   B[i][j] = alpha * acc[j]
    #
    # Vectorize over j using AVX (4 doubles per ymm register).

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9
    push %r10
    push %r11
    push %rax

    # Save arguments
    mov %rdi, %r14        # r14 = m
    mov %rsi, %r15        # r15 = n
    mov %rcx, %r12        # r12 = A
    mov %r8,  %r13        # r13 = B
    # Save alpha to a stack slot
    # After all pushes, rsp has moved down. Alpha was in xmm0.
    # We need to save it. Let's use a stack slot.
    # Current stack frame: rbp, rbx, r12-r15, r9-r11, rax (10 pushes)
    # Plus the initial push rbp.
    # Let's just save alpha at a known offset.
    # The pushes took: 1 (rbp) + 9 (general regs) = 10 * 8 = 80 bytes?
    # Actually: push rbp (1), push rbx (1), push r12 (1), push r13 (1), 
    # push r14 (1), push r15 (1), push r9 (1), push r10 (1), push r11 (1), push rax (1)
    # Total 10 pushes after the function entry.
    # Let's save alpha.
    movsd %xmm0, 80(%rsp)  # Save alpha. Let's verify offset.
    # rsp is currently pointing to the last pushed value (rax).
    # The values are at rsp+0 (rax), rsp+8 (r11), rsp+16 (r10), rsp+24 (r9),
    # rsp+32 (r15), rsp+40 (r14), rsp+48 (r13), rsp+56 (r12), rsp+64 (rbx), rsp+72 (rbp)
    # So 80(%rsp) is free space above the pushed rbp. Good.

    # Loop over i from 0 to m-1
    xor %ebx, %ebx        # i = 0

.LI:
    cmp %r14, %rbx        # i >= m?
    jae .L_done

    # For this i, process all columns j of B
    xor %edx, %edx        # j = 0

    # Vectorized part: process 4 doubles at a time
.LJ_vec:
    cmp %r15, %rdx         # j >= n?
    jae .LJ_done

    # Check if we have at least 4 columns remaining
    mov %r15, %rax
    sub %rdx, %rax
    cmp $4, %rax
    jb .LJ_scalar

    # Vector block for j..j+3
    # Compute &B[i][j]
    mov %rbx, %rax
    imul %r15, %rax        # rax = i * n
    add %rdx, %rax         # rax = i*n + j
    lea (%r13, %rax, 8), %r9   # r9 = &B[i][j]

    # Load B[i][j..j+3] as accumulator
    vmovupd (%r9), %ymm0

    # Inner loop over k from i+1 to m-1
    mov %rbx, %rsi
    inc %rsi               # k = i+1

.LK:
    cmp %r14, %rsi         # k >= m?
    jae .LK_done

    # Compute &A[k][i]
    mov %rsi, %rax
    imul %r14, %rax        # rax = k * m
    add %rbx, %rax         # rax = k*m + i
    lea (%r12, %rax, 8), %r10  # r10 = &A[k][i]

    # Load A[k][i] and broadcast to all 4 lanes
    vmovsd (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Compute &B[k][j]
    mov %rsi, %rax
    imul %r15, %rax        # rax = k * n
    add %rdx, %rax         # rax = k*n + j
    lea (%r13, %rax, 8), %r11  # r11 = &B[k][j]

    # Load B[k][j..j+3]
    vmovupd (%r11), %ymm2

    # ymm0 += ymm1 * ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    inc %rsi
    jmp .LK

.LK_done:
    # Multiply by alpha
    # alpha is a scalar double; broadcast it to all 4 lanes
    # Use vmovddup which takes a memory operand or xmm register in AVX syntax?
    # In Intel syntax: VMOVDDUP YMM, XMM/MEM
    # In AT&T syntax: vmovddup src, dest
    # src must be XMM or MEM. dest must be YMM.
    # We have alpha in memory at 80(%rsp).
    # Alternatively, load to xmm1 then vmovddup xmm1, ymm1
    vmovsd 80(%rsp), %xmm1
    vmovddup %xmm1, %ymm1

    vmulpd %ymm1, %ymm0, %ymm0

    # Store back to B[i][j..j+3]
    vmovupd %ymm0, (%r9)

    # j += 4
    add $4, %edx
    jmp .LJ_vec

    # Scalar tail: process remaining columns one at a time
.LJ_scalar:
    cmp %r15, %rdx
    jae .LJ_done

    # Compute &B[i][j]
    mov %rbx, %rax
    imul %r15, %rax
    add %rdx, %rax
    lea (%r13, %rax, 8), %r9   # r9 = &B[i][j]

    # Load B[i][j]
    vmovsd (%r9), %xmm0         # Use xmm0 as accumulator for scalar case

    # Inner loop over k from i+1 to m-1
    mov %rbx, %rsi
    inc %rsi               # k = i+1

.LK_scalar:
    cmp %r14, %rsi         # k >= m?
    jae .LK_scalar_done

    # Compute &A[k][i]
    mov %rsi, %rax
    imul %r14, %rax        # rax = k * m
    add %rbx, %rax         # rax = k*m + i
    lea (%r12, %rax, 8), %r10  # r10 = &A[k][i]

    # Load A[k][i]
    vmovsd (%r10), %xmm1

    # Compute &B[k][j]
    mov %rsi, %rax
    imul %r15, %rax        # rax = k * n
    add %rdx, %rax         # rax = k*n + j
    lea (%r13, %rax, 8), %r11  # r11 = &B[k][j]

    # Load B[k][j]
    vmovsd (%r11), %xmm2

    # xmm0 += xmm1 * xmm2
    # vfmulsd is AVX-FMA, which might not be available. Use vmulpd and vaddpd.
    vmulpd %xmm1, %xmm2, %xmm3
    vaddpd %xmm3, %xmm0, %xmm0

    inc %rsi
    jmp .LK_scalar

.LK_scalar_done:
    # Multiply by alpha
    vmovsd 80(%rsp), %xmm1
    vmulpd %xmm1, %xmm0, %xmm0

    # Store back to B[i][j]
    vmovsd %xmm0, (%r9)

    # j += 1
    inc %edx
    jmp .LJ_vec

.LJ_done:
    # Next i
    inc %rbx
    jmp .LI

.L_done:
    # Restore stack
    pop %rax
    pop %r11
    pop %r10
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack, "", @progbits
