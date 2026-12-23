    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          // tsteps
    mov    %rsi, %r13          // n
    mov    %rdx, %r14          // A
    mov    %rcx, %r15          // B

tstep_loop:
    test   %r12, %r12
    jle    done

    // update B from A
    mov    %r15, %rdi
    mov    %r14, %rsi
    call   stencil_update

    // update A from B
    mov    %r14, %rdi
    mov    %r15, %rsi
    call   stencil_update

    dec    %r12
    jmp    tstep_loop

done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

// stencil_update(dst, src)   n in r13 from caller
// rdi=dst, rsi=src
stencil_update:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %r13, %r15           // r15 = n
    mov    %rdi, %r14           // r14 = dst
    mov    %rsi, %r13           // r13 = src

    // Broadcast 0.125 to all lanes of ymm15
    movabs $0x3fc0000000000000, %rax
    push   %rax
    vbroadcastsd (%rsp), %ymm15
    pop    %rax

    // i = 1
    mov    $1, %ebx
i_loop:
    mov    %r15, %rax
    sub    $2, %rax
    cmp    %rbx, %rax
    jl     update_done

    // j = 1
    mov    $1, %ebp
j_loop:
    mov    %r15, %rax
    sub    $2, %rax
    cmp    %rbp, %rax
    jl     j_done

    // base(i,j)     -> r10
    mov    %rbx, %rax
    imul   %r15, %rax
    add    %rbp, %rax
    imul   %r15, %rax
    shl    $3, %rax
    mov    %rax, %r10

    // base(i-1,j)   -> r11
    mov    %rbx, %rax
    dec    %rax
    imul   %r15, %rax
    add    %rbp, %rax
    imul   %r15, %rax
    shl    $3, %rax
    mov    %rax, %r11

    // base(i+1,j)   -> r12
    mov    %rbx, %rax
    inc    %rax
    imul   %r15, %rax
    add    %rbp, %rax
    imul   %r15, %rax
    shl    $3, %rax
    mov    %rax, %r12

    // base(i,j-1)   -> r8
    mov    %rbx, %rax
    imul   %r15, %rax
    mov    %rbp, %rcx
    dec    %rcx
    add    %rcx, %rax
    imul   %r15, %rax
    shl    $3, %rax
    mov    %rax, %r8

    // base(i,j+1)   -> r9
    mov    %rbx, %rax
    imul   %r15, %rax
    mov    %rbp, %rcx
    inc    %rcx
    add    %rcx, %rax
    imul   %r15, %rax
    shl    $3, %rax
    mov    %rax, %r9

    // k-loop setup
    mov    %r15, %rsi
    dec    %rsi
    dec    %rsi                  // rsi = n-2 = number of interior k
    mov    $8, %rdx              // rdx = byte offset of current k (k=1)

k_vec_loop:
    cmp    $4, %rsi
    jl     k_scalar_loop

    mov    %r13, %rax
    add    %r10, %rax
    add    %rdx, %rax
    vmovupd (%rax), %ymm0        // center[k..k+3]
    vmovupd -8(%rax), %ymm1      // k-1 .. k+2
    vmovupd 8(%rax), %ymm2       // k+1 .. k+4

    mov    %r13, %rcx
    add    %r11, %rcx
    add    %rdx, %rcx
    vmovupd (%rcx), %ymm3        // i-1

    mov    %r13, %rcx
    add    %r12, %rcx
    add    %rdx, %rcx
    vmovupd (%rcx), %ymm4        // i+1

    mov    %r13, %rcx
    add    %r8, %rcx
    add    %rdx, %rcx
    vmovupd (%rcx), %ymm5        // j-1

    mov    %r13, %rcx
    add    %r9, %rcx
    add    %rdx, %rcx
    vmovupd (%rcx), %ymm6        // j+1

    vaddpd %ymm0, %ymm0, %ymm7   // 2*center

    vaddpd %ymm3, %ymm4, %ymm8
    vsubpd %ymm7, %ymm8, %ymm8   // d_i

    vaddpd %ymm5, %ymm6, %ymm9
    vsubpd %ymm7, %ymm9, %ymm9   // d_j

    vaddpd %ymm1, %ymm2, %ymm10
    vsubpd %ymm7, %ymm10, %ymm10 // d_k

    vaddpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm10, %ymm8, %ymm8  // sum of deltas

    vmulpd %ymm15, %ymm8, %ymm8
    vaddpd %ymm8, %ymm0, %ymm0   // result

    mov    %r14, %rcx
    add    %r10, %rcx
    add    %rdx, %rcx
    vmovupd %ymm0, (%rcx)

    add    $32, %rdx
    sub    $4, %rsi
    jmp    k_vec_loop

k_scalar_loop:
    test   %rsi, %rsi
    jle    k_done

    mov    %r13, %rax
    add    %r10, %rax
    add    %rdx, %rax

    movsd  (%rax), %xmm0        // center
    movsd  -8(%rax), %xmm1      // k-1
    movsd   8(%rax), %xmm2      // k+1

    mov    %r13, %rcx
    add    %r11, %rcx
    add    %rdx, %rcx
    movsd  (%rcx), %xmm3        // i-1

    mov    %r13, %rcx
    add    %r12, %rcx
    add    %rdx, %rcx
    movsd  (%rcx), %xmm4        // i+1

    mov    %r13, %rcx
    add    %r8, %rcx
    add    %rdx, %rcx
    movsd  (%rcx), %xmm5        // j-1

    mov    %r13, %rcx
    add    %r9, %rcx
    add    %rdx, %rcx
    movsd  (%rcx), %xmm6        // j+1

    movsd  %xmm0, %xmm7
    addsd  %xmm0, %xmm7         // 2*center

    movsd  %xmm4, %xmm8
    addsd  %xmm3, %xmm8
    subsd  %xmm7, %xmm8         // d_i

    movsd  %xmm6, %xmm9
    addsd  %xmm5, %xmm9
    subsd  %xmm7, %xmm9         // d_j

    movsd  %xmm2, %xmm10
    addsd  %xmm1, %xmm10
    subsd  %xmm7, %xmm10        // d_k

    addsd  %xmm9, %xmm8
    addsd  %xmm10, %xmm8

    mulsd  %xmm15, %xmm8
    addsd  %xmm8, %xmm0

    mov    %r14, %rcx
    add    %r10, %rcx
    add    %rdx, %rcx
    movsd  %xmm0, (%rcx)

    add    $8, %rdx
    dec    %rsi
    jmp    k_scalar_loop

k_done:
    inc    %rbp
    jmp    j_loop

j_done:
    inc    %rbx
    jmp    i_loop

update_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
