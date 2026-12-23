.text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments to callee-saved registers
    # System V ABI: rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # C
    mov %r8, %rbx           # A
    # r9 = B (keep in r9, caller-saved but we preserve it)

    # ---- Scale C by beta ----
    vbroadcastsd %xmm1, %ymm2        # ymm2 = beta (broadcast to 4 lanes)

    xor %rcx, %rcx                   # i = 0
    mov %r15, %rdi                   # C base address
    mov %r13, %rdx
    shl $3, %rdx                     # rdx = nj * 8 (row stride in bytes)
    mov %rdi, %rsi                   # rsi = current row pointer

scale_i_loop:
    cmp %r12, %rcx
    jge scale_done

    mov %r13, %r8
    and $~3, %r8                     # r8 = nj & ~3 (vector loop limit)
    xor %r10, %r10                   # j = 0

scale_j_vec:
    cmp %r8, %r10
    jge scale_j_scalar
    vmovupd (%rsi,%r10,8), %ymm0     # load 4 doubles from C
    vmulpd %ymm2, %ymm0, %ymm0       # multiply by beta
    vmovupd %ymm0, (%rsi,%r10,8)     # store back
    add $4, %r10
    jmp scale_j_vec

scale_j_scalar:
    cmp %r13, %r10
    jge scale_j_done
    vmovsd (%rsi,%r10,8), %xmm0      # load one double
    vmulsd %xmm1, %xmm0, %xmm0       # multiply by beta
    vmovsd %xmm0, (%rsi,%r10,8)      # store back
    inc %r10
    jmp scale_j_scalar

scale_j_done:
    inc %rcx
    add %rdx, %rsi                   # advance to next row
    jmp scale_i_loop

scale_done:

    # ---- Matrix multiply: C += alpha * A * B ----
    # Compute strides
    mov %r14, %r10
    shl $3, %r10                     # r10 = A_stride = nk * 8
    mov %r13, %r11
    shl $3, %r11                     # r11 = B_stride = C_stride = nj * 8

    # Initial row pointers
    mov %rbx, %rdi                   # A_row = A
    mov %r15, %rsi                   # C_row = C

    # Vector limit for j loop (nj & ~3) stored in rbx (free after A_row setup)
    mov %r13, %rbx
    and $~3, %rbx

    xor %rax, %rax                   # i = 0

i_loop:
    cmp %r12, %rax
    jge done

    xor %rcx, %rcx                   # k = 0
    mov %r9, %r8                     # B_row = B

k_loop:
    cmp %r14, %rcx
    jge k_done

    # Load A[i][k] and multiply by alpha
    vmovsd (%rdi,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2       # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm3        # broadcast to ymm3 (all 4 lanes)

    xor %rdx, %rdx                   # j = 0

j_vec_loop:
    cmp %rbx, %rdx
    jge j_scalar_loop
    vmovupd (%r8,%rdx,8), %ymm0      # load B[k][j:j+4]
    vmovupd (%rsi,%rdx,8), %ymm1      # load C[i][j:j+4]
    vmulpd %ymm3, %ymm0, %ymm4       # ymm4 = alpha*A * B
    vaddpd %ymm4, %ymm1, %ymm1       # ymm1 = C + alpha*A*B
    vmovupd %ymm1, (%rsi,%rdx,8)     # store back
    add $4, %rdx
    jmp j_vec_loop

j_scalar_loop:
    cmp %r13, %rdx
    jge j_done
    vmovsd (%r8,%rdx,8), %xmm4       # load B[k][j]
    vmovsd (%rsi,%rdx,8), %xmm5       # load C[i][j]
    vmulsd %xmm3, %xmm4, %xmm4       # xmm4 = alpha*A * B (xmm3 holds scalar alpha*A)
    vaddsd %xmm4, %xmm5, %xmm5       # xmm5 = C + alpha*A*B
    vmovsd %xmm5, (%rsi,%rdx,8)      # store back
    inc %rdx
    jmp j_scalar_loop

j_done:
    inc %rcx
    add %r11, %r8                    # next B_row (B_stride)
    jmp k_loop

k_done:
    inc %rax
    add %r10, %rdi                   # next A_row (A_stride)
    add %r11, %rsi                   # next C_row (C_stride)
    jmp i_loop

done:
    # Epilogue: restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
