.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    
    # Stack allocation: need (n+2)*8 + 8 bytes for c array and tiny
    # After 5 pushes, %rsp is 8-misaligned
    # We need to subtract a value ≡ 8 (mod 16) to reach 16-alignment
    mov %r12, %rax
    and $1, %rax             # rax = n & 1
    shl $3, %rax             # rax = 8 if n odd, 0 if n even
    mov %r12, %r11
    add $2, %r11             # r11 = n+2
    imul $8, %r11            # r11 = (n+2)*8
    add $8, %r11             # r11 = (n+2)*8 + 8
    add %rax, %r11           # r11 += 8 if n odd (for alignment)
    sub %r11, %rsp
    
    movsd %xmm0, (%rsp)      # Store tiny
    lea 8(%rsp), %r15        # r15 = pointer to c array
    
    # Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny)) for j = -1 to n
    mov $-1, %r9             # j
    
.compute_c:
    cmp %r12, %r9
    jg .end_compute_c
    
    mov %r9, %rax
    add $1, %rax             # j+1
    imul $7, %rax            # 7*(j+1)
    
    movsd (%r13,%rax,8), %xmm1       # rho[j]
    movsd 32(%r13,%rax,8), %xmm2     # p[j]
    movsd 40(%r13,%rax,8), %xmm3     # gamma[j]
    movsd (%rsp), %xmm4              # tiny
    
    # max(rho, tiny)
    comisd %xmm1, %xmm4
    jbe .use_rho
    movsd %xmm1, %xmm4
    jmp .max_computed
.use_rho:
    movsd %xmm1, %xmm4
.max_computed:
    
    # c = sqrt(gamma * p / max(rho, tiny))
    mulsd %xmm2, %xmm3
    divsd %xmm4, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at position (j+1) in c array
    mov %r9, %rax
    add $1, %rax
    movsd %xmm3, (%r15,%rax,8)
    
    inc %r9
    jmp .compute_c
    
.end_compute_c:
    # Process each cell i = 0 to n-1
    mov $0, %r9              # i
    
.process_i:
    cmp %r12, %r9
    jge .end_process_i
    
    mov %r9, %rax
    imul $7, %rax            # 7*i
    
    # Get p[i-1], p[i], p[i+1]
    movsd 32(%r13,%rax,8), %xmm1     # p[i-1]
    movsd 88(%r13,%rax,8), %xmm2     # p[i]
    movsd 144(%r13,%rax,8), %xmm3    # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    comisd %xmm2, %xmm1
    jbe .pmin_ok1
    movsd %xmm2, %xmm1
.pmin_ok1:
    comisd %xmm3, %xmm1
    jbe .pmin_ok2
    movsd %xmm3, %xmm1
.pmin_ok2:
    
    # Get u[i-1] and u[i+1]
    movsd 8(%r13,%rax,8), %xmm4      # u[i-1]
    movsd 120(%r13,%rax,8), %xmm5    # u[i+1]
    subsd %xmm4, %xmm5               # xmm5 = u[i+1] - u[i-1]
    
    # Get c values
    mov %r9, %rax
    movsd (%r15,%rax,8), %xmm4       # c[i-1]
    movsd 8(%r15,%rax,8), %xmm6      # c[i]
    movsd 16(%r15,%rax,8), %xmm7     # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    comisd %xmm6, %xmm4
    jbe .cmin_ok1
    movsd %xmm6, %xmm4
.cmin_ok1:
    comisd %xmm7, %xmm4
    jbe .cmin_ok2
    movsd %xmm7, %xmm4
.cmin_ok2:
    
    # Get pressure difference
    mov %r9, %rax
    imul $7, %rax
    movsd 32(%r13,%rax,8), %xmm2     # p[i-1]
    movsd 144(%r13,%rax,8), %xmm3    # p[i+1]
    subsd %xmm2, %xmm3               # xmm3 = p[i+1] - p[i-1]
    
    # Compute grad = |0.5 * (p[i+1] - p[i-1])|
    movsd %xmm3, %xmm2
    mulsd .LC0(%rip), %xmm2
    andpd .LC1(%rip), %xmm2          # xmm2 = grad
    
    # Compute div = 0.5 * (u[i+1] - u[i-1])
    movsd %xmm5, %xmm0
    mulsd .LC0(%rip), %xmm0          # xmm0 = div
    
    # Check condition 1: grad >= 0.5 * pmin
    movsd %xmm1, %xmm6
    mulsd .LC0(%rip), %xmm6
    comisd %xmm6, %xmm2
    jb .set_shock_0
    
    # Check condition 2: -(0.1*cmin) >= div
    movsd %xmm4, %xmm6
    mulsd .LC2(%rip), %xmm6          # xmm6 = 0.1*cmin
    xorpd .LC3(%rip), %xmm6          # negate
    
    comisd %xmm0, %xmm6
    jb .set_shock_0
    
    # Both conditions true
    movq $1, (%r14,%r9,8)
    jmp .next_i
    
.set_shock_0:
    movq $0, (%r14,%r9,8)
    
.next_i:
    inc %r9
    jmp .process_i
    
.end_process_i:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.section .rodata
.LC0: .double 0.5
.LC1: .quad 0x7fffffffffffffff
.LC2: .double 0.1
.LC3: .quad 0x8000000000000000
