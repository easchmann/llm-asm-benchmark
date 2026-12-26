    .section .rodata
    .align 32
.Lc_0125:
    .long 0x3FC00000, 0x3FC00000, 0x3FC00000, 0x3FC00000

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
    mov %rdx, %r12          # r12 = A (initial src)
    mov %rcx, %r13          # r13 = B (initial dst)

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

    # rbx = 2 * tsteps (total number of half-steps/phases)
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

    # result = 0.125 * (2*center + 6 neighbors)
    vaddpd %ymm1, %ymm1, %ymm1    # 2 * center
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
    vmovsd  (%rsi),            %ymm1
    vmovsd -8(%rsi),           %ymm2
    vmovsd  8(%rsi),           %ymm3
    vmovsd  (%rsi, %r10, 8),   %ymm4
    vmovsd  (%rsi, %r8,  8),   %ymm5
    vmovsd  (%rsi, %r9,  8),   %ymm6
    vmovsd  (%rsi, %rbp, 8),   %ymm7

    vaddsd %ymm1, %ymm1, %ymm1
    vaddsd %ymm4, %ymm1, %ymm1
    vaddsd %ymm5, %ymm1, %ymm1
    vaddsd %ymm6, %ymm1, %ymm1
    vaddsd %ymm7, %ymm1, %ymm1
    vaddsd %ymm3, %ymm1, %ymm1
    vaddsd %ymm2, %ymm1, %ymm1
    vmulsd %ymm0, %ymm1, %ymm1

    vmovsd %ymm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz L_scalar_k

    # Advance to next j: offset += n
    add %r9, %r14
    dec %rax
    jnz L_j_loop

    # Advance to next i: offset += 2n
    lea (%r14, %r9, 2), %r14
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
