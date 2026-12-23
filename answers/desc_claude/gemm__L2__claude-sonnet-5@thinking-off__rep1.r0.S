# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# C = alpha * A*B + beta * C
#
# Algorithm:
#  for i in 0..ni:
#    row_c = C + i*nj
#    scale row_c by beta (handle beta==0 specially to avoid issues with NaN/inf, but
#    per spec we just multiply normally)
#    for k in 0..nk:
#      a_ik = A[i*nk+k]
#      if a_ik != 0 (not required, but helps nothing is assumed) -> just compute
#      t = alpha * a_ik
#      row_b = B + k*nj
#      for j in 0..nj: row_c[j] += t * row_b[j]
#
# We vectorize the inner loop over j with AVX (4 doubles at a time), with a
# scalar tail loop for remaining elements.

    .text
    .globl gemm
    .type gemm,@function

gemm:
    # Save callee-saved registers we use
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save integer args
    mov     %rdi, %r12      # r12 = ni
    mov     %rsi, %r13      # r13 = nj
    mov     %rdx, %r14      # r14 = nk
    mov     %rcx, %rbx      # rbx = C
    mov     %r8,  %rbp      # rbp = A
    mov     %r9,  %r15      # r15 = B

    # Broadcast alpha (xmm0) and beta (xmm1) into ymm registers
    vbroadcastsd %xmm0, %ymm8    # ymm8 = alpha x4
    vbroadcastsd %xmm1, %ymm9    # ymm9 = beta  x4
    vmovsd       %xmm0, %xmm10, %xmm10  # placeholder not needed
    vmovapd      %xmm0, %xmm10   # xmm10 = alpha scalar
    vmovapd      %xmm1, %xmm11   # xmm11 = beta scalar

    # nj in bytes for row stride of C and B
    mov     %r13, %rax
    shl     $3, %rax
    mov     %rax, %r10      # r10 = nj*8 (byte stride for C and B rows)

    mov     %r14, %rax
    shl     $3, %rax
    mov     %rax, %r11      # r11 = nk*8 (byte stride for A rows)

    xor     %rcx, %rcx      # rcx = i (loop counter)

.i_loop:
    cmp     %r12, %rcx
    jge     .done

    # row_c = C + i*nj  (pointer, computed via i*r10 bytes)
    mov     %rcx, %rax
    imul    %r10, %rax
    lea     (%rbx, %rax), %r8    # r8 = row_c pointer

    # row_a_base = A + i*nk (pointer to A row for this i)
    mov     %rcx, %rax
    imul    %r11, %rax
    lea     (%rbp, %rax), %r9    # r9 = pointer to A[i*nk + 0]

    # Step 1: scale row_c by beta: row_c[j] = row_c[j]*beta, for j in 0..nj
    mov     $0, %rdx            # rdx = j
    mov     %r13, %rax
    mov     %rax, %rsi          # rsi = nj (loop bound copy)

.scale_vec_loop:
    mov     %rsi, %rax
    sub     %rdx, %rax
    cmp     $4, %rax
    jl      .scale_tail
    vmovupd (%r8, %rdx, 8), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rdx, 8)
    add     $4, %rdx
    jmp     .scale_vec_loop

.scale_tail:
    cmp     %rsi, %rdx
    jge     .scale_done
    vmovsd  (%r8, %rdx, 8), %xmm1
    vmulsd  %xmm11, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rdx, 8)
    inc     %rdx
    jmp     .scale_tail

.scale_done:

    # Step 2: for k in 0..nk: t = alpha * A[i,k]; row_b = B + k*nj; row_c += t*row_b
    xor     %rdx, %rdx          # rdx = k

.k_loop:
    cmp     %r14, %rdx
    jge     .i_next

    # load A[i,k]
    vmovsd  (%r9, %rdx, 8), %xmm2
    vmulsd  %xmm10, %xmm2, %xmm2   # xmm2 = t = alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm2      # ymm2 = t x4

    # row_b = B + k*nj  => B + rdx*r10 bytes
    mov     %rdx, %rax
    imul    %r10, %rax
    lea     (%r15, %rax), %rdi     # rdi = row_b pointer

    # inner loop over j, vectorized
    xor     %rsi, %rsi             # rsi = j

.j_vec_loop:
    mov     %r13, %rax
    sub     %rsi, %rax
    cmp     $4, %rax
    jl      .j_tail

    vmovupd (%rdi, %rsi, 8), %ymm3     # B[k,j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3        # t * B[...]
    vmovupd (%r8, %rsi, 8), %ymm4      # C[i,j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rsi, 8)

    add     $4, %rsi
    jmp     .j_vec_loop

.j_tail:
    cmp     %r13, %rsi
    jge     .j_done

    vmovsd  (%rdi, %rsi, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r8, %rsi, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8, %rsi, 8)

    inc     %rsi
    jmp     .j_tail

.j_done:
    inc     %rdx
    jmp     .k_loop

.i_next:
    inc     %rcx
    jmp     .i_loop

.done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm, .-gemm
