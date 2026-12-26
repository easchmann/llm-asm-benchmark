    .file   "bicg.S"
    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4

bicg:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments to callee-saved registers
    mov     %rdi, %r12        # r12 = m
    mov     %rsi, %r13        # r13 = n
    mov     %rdx, %r14        # r14 = A
    mov     %rcx, %r15        # r15 = s
    mov     %r8, %rbx         # rbx = q
    # r9 = p (caller-saved, keep as is)
    # r is at original [rsp+8], after 6 pushes (48 bytes), it's at [rsp+56]
    mov     56(%rsp), %rbp    # rbp = r pointer

    # ============================================================
    # Part 1: Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], for i = 0..n-1
    # ============================================================

    xor     %r10, %r10        # i = 0

.Lq_outer:
    cmp     %r13, %r10
    jge     .Lq_done

    # Compute row pointer: &A[i][0] = A + i*m*8
    mov     %r10, %r11
    imul    %r12, %r11, %r11  # r11 = i * m
    lea     (%r14, %r11, 8), %r11  # r11 = A + i*m*8

    # Accumulator for dot product
    vpxor   %ymm0, %ymm0, %ymm0

    xor     %rcx, %rcx        # j = 0

.Lq_inner:
    cmp     %r12, %rcx
    jge     .Lq_row_done

    # Check if at least 4 elements remain
    mov     %r12, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .Lq_tail

    # Vectorized: 4 doubles
    vmovupd (%r11, %rcx, 8), %ymm1
    vmovupd (%r9, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .Lq_inner

.Lq_tail:
    # Scalar tail (1-3 elements)
    cmp     %r12, %rcx
    je      .Lq_row_done

    movsd   (%r11, %rcx, 8), %xmm1
    movsd   (%r9, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2

    # Add to accumulator (element 0 of ymm0)
    vextractf128 $0, %ymm0, %xmm1
    addsd   %xmm2, %xmm1
    vinsertf128 $0, %xmm1, %ymm0, %ymm0

    add     $1, %rcx
    jmp     .Lq_tail

.Lq_row_done:
    # Horizontal sum of ymm0 = [a0, a1, a2, a3]
    # Step 1: a0 += a2, a1 += a3
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a2, a3]
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a0, a1]
    vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3]
    # Step 2: combine
    vshufpd $1, %xmm2, %xmm2, %xmm3 # xmm3 = [a1+a3, a0+a2]
    vaddsd  %xmm3, %xmm2, %xmm2     # xmm2[0] = (a0+a2)+(a1+a3)

    # Store q[i]
    movsd   %xmm2, (%rbx, %r10, 8)

    inc     %r10
    jmp     .Lq_outer

.Lq_done:
    # ============================================================
    # Part 2: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], for j = 0..m-1
    # ============================================================

    # First, zero out s[0..m-1]
    vpxor   %ymm1, %ymm1, %ymm1     # zero vector

    xor     %rcx, %rcx              # j = 0

.Lzero_vec:
    cmp     %r12, %rcx
    jge     .Lzero_tail

    mov     %r12, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .Lzero_tail

    vmovupd %ymm1, (%r15, %rcx, 8)
    add     $4, %rcx
    jmp     .Lzero_vec

.Lzero_tail:
    cmp     %r12, %rcx
    je      .Lzero_done
    vmovupd %xmm1, (%r15, %rcx, 8)
    add     $1, %rcx
    jmp     .Lzero_tail

.Lzero_done:
    # Main loop: for each row i, accumulate into s
    xor     %r10, %r10              # i = 0

.Ls_outer:
    cmp     %r13, %r10
    jge     .Ls_done

    # Load r[i]
    movsd   (%rbp, %r10, 8), %xmm1

    # Row pointer: &A[i][0]
    mov     %r10, %r11
    imul    %r12, %r11, %r11
    lea     (%r14, %r11, 8), %r11

    # Inner loop over columns j
    xor     %rcx, %rcx

.Ls_inner:
    cmp     %r12, %rcx
    jge     .Ls_next_row

    mov     %r12, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .Ls_tail

    # Load A row block (4 doubles)
    vmovupd (%r11, %rcx, 8), %ymm2

    # Broadcast r[i] to all lanes of ymm3
    # Fix: Use vshufpd on a duplicated xmm value
    vshufpd $0x00, %xmm1, %xmm1, %xmm3  # xmm3 = [r_i, r_i]
    vmovlpd %xmm3, %ymm3
    vshufpd $0x00, %xmm3, %xmm3, %xmm3  # ensure both halves are same
    vmovlpd %xmm3, %ymm3

    # Multiply
    vmulpd  %ymm2, %ymm3, %ymm2

    # Load current s block
    vmovupd (%r15, %rcx, 8), %ymm4

    # Add and store
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r15, %rcx, 8)

    add     $4, %rcx
    jmp     .Ls_inner

.Ls_tail:
    cmp     %r12, %rcx
    je      .Ls_next_row

    # Scalar tail
    movsd   (%r11, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r15, %rcx, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r15, %rcx, 8)
    add     $1, %rcx
    jmp     .Ls_tail

.Ls_next_row:
    inc     %r10
    jmp     .Ls_outer

.Ls_done:
    # Epilogue: restore registers
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
