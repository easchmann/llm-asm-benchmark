    .section .rodata
    .align 32
.Lc_0125:
    .quad 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000

    .text
    .globl heat3d
    .align 32
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments: tsteps=%rdi, n=%rsi, A=%rdx, B=%rcx
    mov %rsi, %r9           # r9 = n
    mov %rdx, %r12          # r12 = A (current src)
    mov %rcx, %r13          # r13 = B (current dst)

    # r10 = n*n
    mov %r9, %rax
    imul %rax, %rax
    mov %rax, %r10

    # r8 = -n*n
    neg %rax
    mov %rax, %r8

    # rbp = -n
    mov %r9, %rax
    neg %rax
    mov %rax, %rbp

    # r11 = n-2
    lea -2(%r9), %r11

    # rbx = 2 * tsteps (total number of phases)
    mov %rdi, %rax
    shl $1, %rax
    mov %rax, %rbx

    # ymm0 = 0.125 in all four lanes
    vmovdqa .Lc_0125(%rip), %ymm0

L_phase:
    # Initial row offset: (1*n + 1)*n = n^2 + n  (index of k=0 for i=1,j=1)
    lea (%r10, %r9), %r14
    mov %r11, %r15          # i-loop counter (counts down from n-2)

L_i_loop:
    mov %r11, %rax          # j-loop counter (counts down from n-2)
L_j_loop:
    # Precompute loop counts
    mov %r11, %rcx
    shr $2, %rcx            # rcx = (n-2) / 4  (vector iterations)
    mov %r11, %rdi
    and $3, %rdi            # rdi = (n-2) % 4  (scalar remainder)

    # Pointers to first interior element (k=1) for this (i,j) row
    lea 8(%r12, %r14, 8), %rsi   # rsi = src + (r14+1)*8
    lea 8(%r13, %r14, 8), %rdx   # rdx = dst + (r14+1)*8

    # ---- Vectorized k-loop (4 doubles per iteration) ----
L_vec_k:
    vmovupd  (%rsi),            %ymm1   # center
    vmovupd -8(%rsi),           %ymm2   # k-1 neighbors
    vmovupd  8(%rsi),           %ymm3   # k+1 neighbors
    vmovupd  (%rsi, %r10, 8),   %ymm4   # i+1 neighbors
    vmovupd  (%rsi, %r8,  8),   %ymm5   # i-1 neighbors
    vmovupd  (%rsi, %r9,  8),   %ymm6   # j+1 neighbors
    vmovupd  (%rsi, %rbp, 8),   %ymm7   # j-1 neighbors

    # result = 0.125 * (4*center + 6 neighbors)
    vaddpd %ymm1, %ymm1, %ymm1    # 2 * center
    vaddpd %ymm1, %ymm1, %ymm1    # 4 * center
    vaddpd %ymm4, %ymm1, %ymm1    # + A[i+1,j,k]
    vaddpd %ymm5, %ymm1, %ymm1    # + A[i-1,j,k]
    vaddpd %ymm6, %ymm1, %ymm1    # + A[i,j+1,k]
    vaddpd %ymm7, %ymm1, %ymm1    # + A[i,j-1,k]
    vaddpd %ymm3, %ymm1, %ymm1    # + A[i,j,k+1]
    vaddpd %ymm2, %ymm1, %ymm1    # + A[i,j,k-1]
    vmulpd %ymm0, %ymm1, %ymm1    # * 0.125

    vmovupd %ymm1, (%rdx)

    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jnz L_vec_k

    # ---- Scalar tail (1 to 3 remaining elements) ----
L_scalar_k:
    vmovsd  (%rsi),            %xmm1
    vmovsd -8(%rsi),           %xmm2
    vmovsd  8(%rsi),           %xmm3
    vmovsd  (%rsi, %r10, 8),   %xmm4
    vmovsd  (%rsi, %r8,  8),   %xmm5
    vmovsd  (%rsi, %r9,  8),   %xmm6
    vmovsd  (%rsi, %rbp, 8),   %xmm7

    vaddsd %xmm1, %xmm1, %xmm1   # 2 * center
    vaddsd %xmm1, %xmm1, %xmm1   # 4 * center
    vaddsd %xmm4, %xmm1, %xmm1   # + A[i+1,j,k]
    vaddsd %xmm5, %xmm1, %xmm1   # + A[i-1,j,k]
    vaddsd %xmm6, %xmm1, %xmm1   # + A[i,j+1,k]
    vaddsd %xmm7, %xmm1, %xmm1   # + A[i,j-1,k]
    vaddsd %xmm3, %xmm1, %xmm1   # + A[i,j,k+1]
    vaddsd %xmm2, %xmm1, %xmm1   # + A[i,j,k-1]
    vmulsd %xmm0, %xmm1, %xmm1   # * 0.125

    vmovsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz L_scalar_k

    # Advance to next j: offset += n
    add %r9, %r14
    dec %rax
    jnz L_j_loop

    # Advance to next i: j-loop already added (n-2)*n,
    # need total of n^2, so add n^2 - (n-2)*n = 2n
    lea 0(%r14, %r9, 2), %r14
    dec %r15
    jnz L_i_loop

    # Swap source and destination for next phase
    xchg %r12, %r13
    dec %rbx
    jnz L_phase

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
