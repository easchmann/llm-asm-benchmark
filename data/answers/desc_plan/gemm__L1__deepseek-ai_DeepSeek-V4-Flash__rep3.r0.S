.globl gemm

.text

gemm:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move parameters to callee-saved registers (they survive across calls)
    mov %rdi, %r12      # ni
    mov %rsi, %r13      # nj
    mov %rdx, %r14      # nk
    mov %rcx, %r15      # C base
    mov %r8, %rbx       # A base
    mov %r9, %rbp       # B base

    # Store alpha and beta in xmm14, xmm15
    vmovsd %xmm0, %xmm14    # alpha
    vmovsd %xmm1, %xmm15    # beta

    # Precompute strides (in bytes)
    imul %r13, %r13  # nj * nj? No, we want stride = nj * 8
    # Actually, need to compute row strides:
    # C row stride = nj * 8
    # A row stride = nk * 8
    # B row stride = nj * 8

    # Compute strides in bytes
    # Use temporary registers rax, rcx, rdx for stride
    mov %r13, %rax       # nj
    shl $3, %rax         # nj * 8
    mov %rax, %r11       # r11 = C row stride (bytes)

    mov %r14, %rcx       # nk
    shl $3, %rcx         # nk * 8
    mov %rcx, %r10       # r10 = A row stride (bytes)

    # B row stride = nj * 8 = r11 (already in r11)

    # Outer loop over i
    mov $0, %rsi         # i = 0

.Li_loop:
    cmp %r12, %rsi
    jge .Ldone_i

    # Compute C_row = C + i * nj*8
    mov %rsi, %rax       # i
    imul %r11, %rax      # i * (nj*8)
    add %r15, %rax       # + C base -> rax = C_row

    # Compute A_row = A + i * nk*8
    mov %rsi, %rcx       # i
    imul %r10, %rcx      # i * (nk*8)
    add %rbx, %rcx       # + A base -> rcx = A_row

    # ---- Phase 1: Beta scaling of entire C_row ----
    # Vector part: process j in blocks of 4
    mov %r13, %rdx       # j = nj
    and $-4, %rdx        # floor to multiple of 4 -> vector count (in elements)
    mov %rdx, %rdi       # save vector count in rdi (will reuse later)

    # Broadcast beta to ymm15
    vbroadcastsd %xmm15, %ymm15

    # j = 0
    mov $0, %rdx
.Lbeta_vec_loop:
    cmp %rdi, %rdx       # compare j with vector count (elements)
    jge .Lbeta_tail

    # Load C[j..j+3]
    vmovupd (%rax,%rdx,8), %ymm0
    # Multiply by beta
    vmulpd %ymm15, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%rax,%rdx,8)

    add $4, %rdx
    jmp .Lbeta_vec_loop

.Lbeta_tail:
    # Tail for j = vector_count .. nj-1
    # Use scalar loop
.Lbeta_tail_loop:
    cmp %r13, %rdx       # j < nj?
    jge .Lbeta_done

    # C[j] = beta * C[j]
    movsd (%rax,%rdx,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rax,%rdx,8)

    inc %rdx
    jmp .Lbeta_tail_loop

.Lbeta_done:
    # ---- Phase 2: k-loop ----
    # rcx = A_row pointer (current row of A)
    # rbp = B base

    mov $0, %r8          # k = 0
.Lk_loop:
    cmp %r14, %r8
    jge .Ldone_k

    # Load A[i][k] = (rcx)[k*8]
    # Compute scalar alpha * A[i][k]
    movsd 0(%rcx,%r8,8), %xmm0   # A[i][k]
    mulsd %xmm14, %xmm0           # * alpha

    # Broadcast this scalar to ymm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha * A[i][k] broadcast

    # Now inner j loop in blocks of 4
    # B_row = B + k * nj*8
    mov %r8, %r9         # k
    imul %r11, %r9       # k * (nj*8)
    add %rbp, %r9        # r9 = B_row (current row of B)

    # j = 0
    mov $0, %rdx
.Lj_vec_loop:
    cmp %rdi, %rdx       # compare j with vector count
    jge .Lj_tail

    # Load C[j..j+3]
    vmovupd (%rax,%rdx,8), %ymm1
    # Load B[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm2
    # C[j..j+3] += (alpha*A[i][k]) * B[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm1
    # Store back
    vmovupd %ymm1, (%rax,%rdx,8)

    add $4, %rdx
    jmp .Lj_vec_loop

.Lj_tail:
    # Scalar tail for j = vector_count .. nj-1
.Lj_tail_loop:
    cmp %r13, %rdx
    jge .Ldone_j

    # C[j] += (alpha*A[i][k]) * B[k][j]
    movsd (%rax,%rdx,8), %xmm1
    movsd (%r9,%rdx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax,%rdx,8)

    inc %rdx
    jmp .Lj_tail_loop

.Ldone_j:
    inc %r8              # k++
    jmp .Lk_loop

.Ldone_k:
    # Advance to next row of C: update rax by nj*8
    # Actually, we recompute per i, so just inc i
    inc %rsi
    jmp .Li_loop

.Ldone_i:
    # Restore callee-saved registers in reverse order
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
