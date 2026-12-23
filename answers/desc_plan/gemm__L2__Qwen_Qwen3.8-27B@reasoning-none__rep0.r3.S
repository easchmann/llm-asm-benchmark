    .text
    .globl gemm
    .p2align 4

    .intel_syntax noprefix
    .code64

    gemm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # After 5 pushes, the original stack frame (with args 8,9) is at rsp+40
    # A was at original_rsp+8 = current_rsp + 40 + 8 = current_rsp + 48
    # B was at original_rsp+16 = current_rsp + 40 + 16 = current_rsp + 56

    # Save all arguments to callee-saved registers and stack
    mov    %rdi, %r15            # ni
    mov    %rsi, %rbx            # nj
    mov    %rdx, %r12            # nk
    mov    48(%rsp), %r13        # A
    mov    56(%rsp), %r14        # B
    mov    %r9, %r10             # C

    # Load alpha and beta into YMM registers (broadcast)
    # %rcx = alpha, %r8 = beta
    movsd  %rcx, %xmm0
    vbroadcastsd %ymm0, %xmm0    # ymm0 = alpha
    movsd  %r8, %xmm1
    vbroadcastsd %ymm1, %xmm1    # ymm1 = beta

    # Precompute stride factors in bytes
    # A row stride: nk * 8
    # B/C row stride: nj * 8

    # i loop
    xor    %rax, %rax            # i = 0

.Li_loop:
    cmp    %r15, %rax
    jae    .Ldone

    # Compute base of row i in A: A + i * nk * 8
    mov    %r12, %r8             # nk
    imul   %rax, %r8             # i * nk
    shl    $3, %r8               # * 8
    lea    (%r13, %r8), %r8      # r8 = rowA_ptr

    # Compute base of row i in C: C + i * nj * 8
    mov    %rbx, %r9             # nj
    imul   %rax, %r9             # i * nj
    shl    $3, %r9               # * 8
    lea    (%r10, %r9), %r9      # r9 = rowC_ptr

    # j_block loop: process 4 doubles at a time
    xor    %rsi, %rsi            # jb = 0

.Lj_loop:
    cmp    %rbx, %rsi
    jae    .Lnext_i

    # Determine remaining elements in this j-block
    mov    %rbx, %r11
    sub    %rsi, %r11            # r11 = nj - jb
    cmp    $4, %r11
    jae    .Lfull_block

    # Tail: 1, 2, or 3 elements
    and    %k1, %k1              # clear mask
    cmp    $1, %r11
    je     .Lmask_set
    cmp    $2, %r11
    je     .Lmask_set
    or     $7, %k1               # 3 elements: lanes 0,1,2
    jmp    .Lk_start

.Lmask_set:
    # r11 is 1 or 2
    mov    %r11, %r12            # save count
    cmp    $1, %r12
    jne    .Lmask_or_2
    or     $1, %k1               # 1 element: lane 0
    jmp    .Lk_start
.Lmask_or_2:
    or     $3, %k1               # 2 elements: lanes 0,1

.Lfull_block:
    or     $15, %k1              # all 4 lanes valid

.Lk_start:
    # Initialize accumulator
    vpxor  %ymm2, %ymm2, %ymm2   # ymm2 = 0.0

    # k loop
    xor    %r11, %r11            # k = 0

.Lk_loop:
    cmp    %r12, %r11
    jae    .Lk_done

    # Load A[i][k]
    mov    %r11, %r12            # save k
    shl    $3, %r12
    lea    (%r8, %r12), %r12
    movsd  (%r12), %xmm3
    vbroadcastsd %ymm3, %xmm3    # ymm3 = a_val

    # Load B[k][jb..jb+3]
    # B + k * nj * 8 + jb * 8
    mov    %rbx, %r12            # nj
    imul   %r11, %r12            # k * nj
    shl    $3, %r12              # * 8
    mov    %rsi, %r14            # jb
    shl    $3, %r14              # jb * 8
    lea    (%r12, %r14), %r12
    lea    (%r14, %r12), %r12    # Wait, that's wrong. Let me redo.

    # Actually: address = B + k * nj * 8 + jb * 8
    # So: lea (%r14_base, %r12_scaled), where r14_base = B + jb*8, r12_scaled = k*nj*8
    # Let me recompute:
    # temp1 = k * nj * 8
    # temp2 = jb * 8
    # addr = B + temp1 + temp2

    mov    %rbx, %r12            # nj
    imul   %r11, %r12            # k * nj
    shl    $3, %r12              # * 8
    lea    (%r14, %r12), %r12    # Wait, r14 is B? No, r14 was used for jb*8. Let me fix.

    # I made an error: r14 is B, not jb*8. Let me reload B pointer.
    # r14 = B (base pointer)
    # So: lea (%r14, %r12), %r12 gives B + k*nj*8
    # Then add jb*8:
    mov    %rsi, %r15            # jb
    shl    $3, %r15              # jb * 8
    lea    (%r12, %r15), %r12    # B + k*nj*8 + jb*8

    # Load B values with mask
    vmovupd %ymm4, [%r12]{k1}

    # FMA: ymm2 += ymm3 * ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm2

    inc    %r11
    jmp    .Lk_loop

.Lk_done:
    # Now: ymm2 = sum of a_val * b_val over k
    # Compute: result = alpha * ymm2 + beta * C[i][jb..jb+3]
    # Load C[i][jb..jb+3]
    mov    %rsi, %r11            # jb
    shl    $3, %r11              # jb * 8
    lea    (%r9, %r11), %r11     # rowC_ptr + jb*8 = C + i*nj*8 + jb*8

    vmovupd %ymm5, [%r11]{k1}

    # result = alpha * ymm2 + beta * ymm5
    vfmadd231pd %ymm5, %ymm1, %ymm2   # ymm2 = alpha*ymm2 + beta*ymm5

    # Store result
    vmovupd [%r11]{k1}, %ymm2

    # Next j-block
    add    $4, %rsi
    jmp    .Lj_loop

.Lnext_i:
    inc    %rax
    jmp    .Li_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .file   "gemm.S"
