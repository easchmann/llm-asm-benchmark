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

    # System V ABI:
    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # xmm0=alpha, xmm1=beta
    # Save arguments to callee-saved registers
    mov %rdi, %r12          # ni
    mov %rsi, %r13          # nj
    mov %rdx, %r14          # nk
    mov %rcx, %r15          # C base
    mov %r8, %rbx           # A base
    # r9 = B base (keep in r9)

    # Save alpha and beta to callee-saved XMM registers (xmm6, xmm7)
    vmovapd %xmm0, %xmm6    # alpha
    vmovapd %xmm1, %xmm7    # beta

    # ---- Scale C by beta ----
    vbroadcastsd %xmm7, %ymm2        # ymm2 = beta (broadcast to 4 lanes)

    xor %rax, %rax                   # i = 0
    mov %r15, %rsi                   # rsi = current C row pointer
    mov %r13, %rdx
    shl $3, %rdx                     # rdx = nj * 8 (row stride in bytes)

scale_i_loop:
    cmp %r12, %rax
    jge scale_done

    # Vector loop limit: nj & ~3
    mov %r13, %rcx
    and $~3, %rcx
    xor %rdi, %rdi                   # j = 0

scale_j_vec:
    cmp %rcx, %rdi
    jge scale_j_scalar
    vmovupd (%rsi,%rdi,8), %ymm0     # load 4 doubles from C
    vmulpd %ymm2, %ymm0, %ymm0       # multiply by beta
    vmovupd %ymm0, (%rsi,%rdi,8)     # store back
    add $4, %rdi
    jmp scale_j_vec

scale_j_scalar:
    cmp %r13, %rdi
    jge scale_j_done
    vmovsd (%rsi,%rdi,8), %xmm0      # load one double
    vmulsd %xmm7, %xmm0, %xmm0       # multiply by beta (scalar)
    vmovsd %xmm0, (%rsi,%rdi,8)      # store back
    inc %rdi
    jmp scale_j_scalar

scale_j_done:
    inc %rax
    add %rdx, %rsi                   # advance to next row
    jmp scale_i_loop

scale_done:

    # ---- Matrix multiply: C += alpha * A * B ----
    # Compute strides in bytes
    mov %r14, %r10
    shl $3, %r10                     # r10 = A_stride = nk * 8
    mov %r13, %r11
    shl $3, %r11                     # r11 = B_stride = C_stride = nj * 8

    # Vector limit for j loop (nj & ~3)
    mov %r13, %rbp
    and $~3, %rbp                    # rbp = vector limit (callee-saved, ok to use)

    # Initial row pointers
    mov %rbx, %rdi                   # A_row = A
    mov %r15, %rsi                   # C_row = C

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
    vmovsd (%rdi,%rcx,8), %xmm0      # load A[i][k]
    vmulsd %xmm6, %xmm0, %xmm0       # xmm0 = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm3        # broadcast to ymm3 (all 4 lanes)

    xor %rdx, %rdx                   # j = 0

j_vec_loop:
    cmp %rbp, %rdx
    jge j_scalar_loop
    vmovupd (%r8,%rdx,8), %ymm4      # load B[k][j:j+4] into ymm4
    vmovupd (%rsi,%rdx,8), %ymm5     # load C[i][j:j+4] into ymm5
    vmulpd %ymm3, %ymm4, %ymm4       # ymm4 = alpha*A * B
    vaddpd %ymm4, %ymm5, %ymm5       # ymm5 = C + alpha*A*B
    vmovupd %ymm5, (%rsi,%rdx,8)     # store back
    add $4, %rdx
    jmp j_vec_loop

j_scalar_loop:
    cmp %r13, %rdx
    jge j_done
    vmovsd (%r8,%rdx,8), %xmm4       # load B[k][j]
    vmovsd (%rsi,%rdx,8), %xmm5      # load C[i][j]
    vmulsd %xmm0, %xmm4, %xmm4       # xmm4 = alpha*A * B (xmm0 holds scalar alpha*A)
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
