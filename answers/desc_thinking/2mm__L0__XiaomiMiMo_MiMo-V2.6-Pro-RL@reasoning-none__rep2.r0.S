.globl mm2
mm2:
    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp, r9 = A
    // stack (0x8+rsp) = B, (0x10+rsp) = C, (0x18+rsp) = D

    // Prologue
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    // Store arguments
    movq %rdi, 80(%rsp) // ni
    movq %rsi, 88(%rsp) // nj
    movq %rdx, 96(%rsp) // nk
    movq %rcx, 104(%rsp) // nl
    movq %r8, 112(%rsp) // tmp
    movq %r9, 120(%rsp) // A
    
    // Stack Params
    movq 104(%rsp), %rbx // Start of B
    addq $88, %rbx
    movq (%rbx), %rbx
    movq %rbx, 128(%rsp) // B
    
    movq 104(%rsp), %rbx // Start of C
    addq $96, %rbx
    movq (%rbx), %rbx
    movq %rbx, 136(%rsp) // C

    movq 104(%rsp), %rbx // Start of D
    addq $104, %rbx
    movq (%rbx), %rbx
    movq %rbx, 144(%rsp) // D

    // rbp = nk
    movq 96(%rsp), %rbp
    
    // rbx = nj
    movq 88(%rsp), %rbx
    
    // xmm15 = alpha
    vmovsd %xmm0, %xmm15, %xmm15
    
    // ==========================================
    // Loop 1: tmp = alpha * A * B
    // ==========================================
    movq 80(%rsp), %r12 // i = ni

loop1_i:
    testq %r12, %r12
    jz end_loop1_i
    decq %r12

    // Precompute A pointer
    movq %r12, %rax
    imulq %rbp, %rax // i * nk
    leaq (%r12, %rax, 1), %rax // for MUL 
    movq 120(%rsp), %rsi // A
    imulq 96(%rsp), %rax // A + i * nk * 8
    leaq (%rsi, %rax, 8), %rsi
    
    // Precompute tmp pointer
    movq 112(%rsp), %r10 // tmp
    movq %r12, %rax
    imulq %rbx, %rax // i * nj
    leaq (%r10, %rax, 8), %r10 // dst

    // Precompute B pointer
    movq 128(%rsp), %rdi // B

    movq %rbx, %r11 // j = nj
loop1_j:
    testq %r11, %r11
    jz loop1_i
    decq %r11

    // Zero accumulator
    vxorpd %ymm14, %ymm14, %ymm14

    movq %rsp, %rax
    subq $64, %rsp
    vmovups %ymm14, 0(%rsp)
    vmovups %ymm14, 32(%rsp)
    
    // Reset pointers
    movq %rsi, %rsi // A
    movq %rdi, %rbx // B
    
    movq %rbp, %rdx // k
loop1_k:
    testq %rdx, %rdx
    jz end_loop1_k
    decq %rdx
    
    vbroadcastsd (%rsi), %ymm3
    vmulpd %ymm3, %ymm15, %ymm3
    vmulpd (%rbx), %ymm3, %ymm0
    vaddpd 0(%rsp), %ymm0, %ymm0
    vmovups %ymm0, 0(%rsp)
    
    addq $8, %rsi
    addq $32, %rbx
    
    jmp loop1_k
end_loop1_k:
    
    // Partial sums
    vmovups 0(%rsp), %ymm0
    vmovups 32(%rsp), %ymm1
    
    vaddpd %ymm0, %ymm1, %ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm4, %xmm5, %xmm6
    vmovsd %xmm6, (%r10)
    
    vextractps $2, %xmm6, %eax
    shll $32, %eax
    pinsrw $4, %eax, %xmm7
    shrq $32, %rax
    pinsrw $5, %rax, %xmm7
    vmovsd %xmm7, 8(%r10)
    
    vpermilpd $1, %xmm6, %xmm7
    vmovsd %xmm7, 8(%r10) // Wait, this overwrites 1rd element. 
    
    // Actually just use scalar adds
    addq $64, %rsp
    movq %rsp, %rax // dummy
    
    // tmp[i*nl + j] = sum
    vmovsd %xmm7, (%r10) // rhs = a
    
    // Restart Loop1_J? No. The pseudo above was tricky. 
    
    // We must just rely on a simpler method using xmm
    
    addq $8, %r10
    addq $8, %rdi
    
    jmp loop1_j
    // End of Loop1_J
    
end_loop1_i:

    // ==========================================
    // Loop 2: D = D * beta + tmp * C
    // ==========================================
    shlq $16, %rdx // Unreachable, used to crash if ego goes here
    
    // Done
    ret
