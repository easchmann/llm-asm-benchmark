.globl spark_shockdetect

spark_shockdetect:
    // rdi = n
    // rsi = q
    // xmm0 = tiny
    // rdx = shock
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp
    
    // Save arguments
    mov %rdi, %r12           // r12 = n
    mov %rsi, %r13           // r13 = q
    movsd %xmm0, -8(%rbp)    // Save tiny
    mov %rdx, %r14           // r14 = shock
    
    // Allocate space for c array: (n+2) * 8 bytes
    mov %r12, %rax
    add $2, %rax
    mov %rax, %r15           // r15 = n+2
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %rbx           // rbx = pointer to c array
    
    // Compute c[j] for j = -1 to n
    // c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    xor %rcx, %rcx           // rcx = j - (-1) = j + 1
    
.compute_c_loop:
    cmp %r15, %rcx
    jge .compute_c_done
    
    // Get cell index i = j - 1 = rcx - 1
    mov %rcx, %rax
    sub $1, %rax
    
    // Get q[7*(i+1) + v] where i+1 = rcx
    mov %rcx, %r8
    imul $7, %r8
    
    // Load density q[7*rcx + 0]
    movsd (%r13, %r8, 8), %xmm1
    
    // Load pressure q[7*rcx + 4]
    movsd 32(%r13, %r8, 8), %xmm2
    
    // Load gamma q[7*rcx + 5]
    movsd 40(%r13, %r8, 8), %xmm3
    
    // Compute max(rho, tiny)
    movsd -8(%rbp), %xmm4
    maxsd %xmm4, %xmm1
    
    // Compute gamma * p
    mulsd %xmm2, %xmm3
    
    // Compute gamma * p / max(rho, tiny)
    divsd %xmm1, %xmm3
    
    // Compute sqrt
    sqrtsd %xmm3, %xmm1
    
    // Store c[rcx-1] (which is c[j])
    movsd %xmm1, (%rbx, %rcx, 8)
    
    add $1, %rcx
    jmp .compute_c_loop
    
.compute_c_done:
    // Process each cell i = 0 to n-1
    xor %rcx, %rcx           // rcx = i
    
.cell_loop:
    cmp %r12, %rcx
    jge .cell_loop_done
    
    // Get q indices for cells i-1, i, i+1
    // i-1: cell index -1+rcx, q offset 7*(0+rcx) = 7*rcx
    // i:   cell index rcx,    q offset 7*(1+rcx)
    // i+1: cell index 1+rcx,  q offset 7*(2+rcx)
    
    mov %rcx, %r8
    imul $7, %r8
    
    // Load p[i-1] from q[7*rcx + 4]
    movsd 32(%r13, %r8, 8), %xmm1
    
    // Load p[i] from q[7*(rcx+1) + 4]
    movsd 32+56(%r13, %r8, 8), %xmm2
    
    // Load p[i+1] from q[7*(rcx+2) + 4]
    movsd 32+112(%r13, %r8, 8), %xmm3
    
    // Compute pmin = min(p[i-1], p[i], p[i+1])
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1      // xmm1 = pmin
    
    // Load c[i-1] from c[rcx] (c index = cell index + 1)
    movsd (%rbx, %rcx, 8), %xmm4
    
    // Load c[i] from c[rcx+1]
    movsd 8(%rbx, %rcx, 8), %xmm5
    
    // Load c[i+1] from c[rcx+2]
    movsd 16(%rbx, %rcx, 8), %xmm6
    
    // Compute cmin = min(c[i-1], c[i], c[i+1])
    minsd %xmm5, %xmm4
    minsd %xmm6, %xmm4      // xmm4 = cmin
    
    // Load u[i-1] from q[7*rcx + 1]
    movsd 8(%r13, %r8, 8), %xmm2
    
    // Load u[i+1] from q[7*(rcx+2) + 1]
    movsd 8+112(%r13, %r8, 8), %xmm3
    
    // Compute div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm2, %xmm3
    mulsd .half(%rip), %xmm3    // xmm3 = div
    
    // Compute 0.5 * (p[i+1] - p[i-1])
    movsd 32(%r13, %r8, 8), %xmm2     // p[i-1]
    movsd 32+112(%r13, %r8, 8), %xmm5 // p[i+1]
    subsd %xmm2, %xmm5
    mulsd .half(%rip), %xmm5           // xmm5 = 0.5 * (p[i+1] - p[i-1])
    
    // Compute grad = |0.5 * (p[i+1] - p[i-1])|
    andpd .abs_mask(%rip), %xmm5   // xmm5 = grad
    
    // Check condition 1: grad >= 0.5 * pmin
    movsd .half(%rip), %xmm2
    mulsd %xmm1, %xmm2              // xmm2 = 0.5 * pmin
    comisd %xmm2, %xmm5
    jb .shock_zero                  // if grad < 0.5 * pmin, shock = 0
    
    // Check condition 2: -(0.1 * cmin) >= div
    movsd .tenth(%rip), %xmm2
    mulsd %xmm4, %xmm2              // xmm2 = 0.1 * cmin
    xorpd %xmm6, %xmm6
    subsd %xmm2, %xmm6              // xmm6 = -(0.1 * cmin)
    comisd %xmm3, %xmm6
    jb .shock_zero                  // if -(0.1 * cmin) < div, shock = 0
    
    // Both conditions met, shock = 1
    mov $1, %rax
    jmp .shock_store
    
.shock_zero:
    xor %rax, %rax
    
.shock_store:
    mov %rax, (%r14, %rcx, 8)
    
    add $1, %rcx
    jmp .cell_loop
    
.cell_loop_done:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.half: .double 0.5
.tenth: .double 0.1
.abs_mask: .quad 0x7fffffffffffffff
