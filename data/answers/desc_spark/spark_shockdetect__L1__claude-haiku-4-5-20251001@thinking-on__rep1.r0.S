.section .rodata

.align 8
const_half: .double 0.5

.align 8
const_tenth: .double 0.1

.align 16
const_abs_mask_packed:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 16
const_sign_mask_packed:
    .quad 0x8000000000000000
    .quad 0x8000000000000000

.section .text

.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    # Arguments:
    # %rdi = n (long)
    # %rsi = q (const double *)
    # %xmm0 = tiny (double)
    # %rdx = shock (long *)
    
    # Allocate space for c array: (n+2) * 8 bytes
    lea 2(%rdi), %r8        # r8 = n + 2
    shl $3, %r8             # r8 = (n + 2) * 8
    sub %r8, %rsp           # allocate on stack
    mov %rsp, %r9           # r9 = pointer to c array
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    
    # Compute c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny)) for j = -1 to n
    
    mov $-1, %r12           # j = -1
    
.compute_c_loop:
    cmp %rdi, %r12          # j > n?
    jg .compute_c_done
    
    # Cell j is at q index 7*(j+1)
    mov %r12, %r11
    add $1, %r11
    imul $7, %r11           # r11 = 7*(j+1)
    
    # Load rho[j] = q[7*(j+1)+0]
    movsd (%rsi,%r11,8), %xmm1
    
    # Load p[j] = q[7*(j+1)+4]
    movsd 32(%rsi,%r11,8), %xmm2    # 4*8 = 32
    
    # Load gamma[j] = q[7*(j+1)+5]
    movsd 40(%rsi,%r11,8), %xmm3    # 5*8 = 40
    
    # Compute max(rho[j], tiny)
    maxsd %xmm0, %xmm1
    
    # Compute gamma[j] * p[j]
    mulsd %xmm2, %xmm3
    
    # Divide by max(rho[j], tiny)
    divsd %xmm1, %xmm3
    
    # Take square root
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at r9 + (j+1)*8
    mov %r12, %r11
    add $1, %r11
    movsd %xmm3, (%r9,%r11,8)
    
    inc %r12
    jmp .compute_c_loop
    
.compute_c_done:
    
    # Process each cell i = 0 to n-1
    xor %r12, %r12          # i = 0
    
.process_cell_loop:
    cmp %rdi, %r12          # i >= n?
    jge .process_cell_done
    
    # Load pressure values p[i-1], p[i], p[i+1]
    # Cell i-1 is at q index 7*i, cell i at 7*(i+1), cell i+1 at 7*(i+2)
    
    mov %r12, %r11
    imul $7, %r11
    movsd 32(%rsi,%r11,8), %xmm2    # p[i-1]
    
    mov %r12, %r11
    add $1, %r11
    imul $7, %r11
    movsd 32(%rsi,%r11,8), %xmm3    # p[i]
    
    mov %r12, %r11
    add $2, %r11
    imul $7, %r11
    movsd 32(%rsi,%r11,8), %xmm4    # p[i+1]
    
    # Compute pmin = min(p[i-1], p[i], p[i+1])
    movsd %xmm2, %xmm5
    minsd %xmm3, %xmm5
    minsd %xmm4, %xmm5
    
    # Load velocity values u[i-1], u[i+1] (offset 1 = 8 bytes)
    mov %r12, %r11
    imul $7, %r11
    movsd 8(%rsi,%r11,8), %xmm6     # u[i-1]
    
    mov %r12, %r11
    add $2, %r11
    imul $7, %r11
    movsd 8(%rsi,%r11,8), %xmm7     # u[i+1]
    
    # Compute div = 0.5 * (u[i+1] - u[i-1])
    movsd %xmm7, %xmm8
    subsd %xmm6, %xmm8
    mulsd const_half(%rip), %xmm8
    
    # Load c values c[i-1], c[i], c[i+1]
    mov %r12, %r11
    movsd (%r9,%r11,8), %xmm9       # c[i-1]
    
    mov %r12, %r11
    add $1, %r11
    movsd (%r9,%r11,8), %xmm10      # c[i]
    
    mov %r12, %r11
    add $2, %r11
    movsd (%r9,%r11,8), %xmm11      # c[i+1]
    
    # Compute cmin = min(c[i-1], c[i], c[i+1])
    movsd %xmm9, %xmm12
    minsd %xmm10, %xmm12
    minsd %xmm11, %xmm12
    
    # Compute grad = |0.5 * (p[i+1] - p[i-1])|
    movsd %xmm4, %xmm13
    subsd %xmm2, %xmm13
    mulsd const_half(%rip), %xmm13
    
    # Take absolute value
    movapd const_abs_mask_packed(%rip), %xmm1
    andpd %xmm1, %xmm13
    
    # Compute 0.5 * pmin
    movsd %xmm5, %xmm1
    mulsd const_half(%rip), %xmm1
    
    # Compute 0.1 * cmin then negate it
    movsd %xmm12, %xmm14
    mulsd const_tenth(%rip), %xmm14
    
    # Negate by XORing with sign bit mask
    movapd const_sign_mask_packed(%rip), %xmm15
    pxor %xmm15, %xmm14
    
    # Check first condition: grad >= 0.5 * pmin
    comisd %xmm1, %xmm13
    jb .cell_no_shock
    
    # Check second condition: -(0.1*cmin) >= div
    comisd %xmm8, %xmm14
    jb .cell_no_shock
    
    # Both conditions satisfied: shock[i] = 1
    mov $1, %rax
    mov %rax, (%rdx,%r12,8)
    jmp .cell_next
    
.cell_no_shock:
    # Condition failed: shock[i] = 0
    mov $0, %rax
    mov %rax, (%rdx,%r12,8)
    
.cell_next:
    inc %r12
    jmp .process_cell_loop
    
.process_cell_done:
    
    # Restore registers
    pop %r13
    pop %r12
    pop %rbx
    
    # Deallocate space
    add %r8, %rsp
    
    ret
