.text
.globl spark_shockdetect

spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp            # Allocate space for local variables
    
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = tiny (double)
    # rdx = shock (pointer to output array)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    movsd %xmm0, -8(%rbp)    # save tiny on stack
    mov %rdx, %r14           # r14 = shock
    
    # Allocate space for c array: (n+2) * 8 bytes
    # We'll store c values on the stack
    # c[-1] at -16(%rbp), c[0] at -24(%rbp), ..., c[n] at -16-8*(n+1)
    
    mov $-1, %r15            # r15 = j (cell index from -1 to n)
    
.compute_c_loop:
    cmp %r12, %r15
    jg .compute_c_done
    
    # Calculate index: q[7*(j+1) + v]
    mov %r15, %rax
    add $1, %rax
    imul $7, %rax
    
    # Get density (v=0)
    movsd (%r13,%rax,8), %xmm1
    
    # Get pressure (v=4)
    movsd 32(%r13,%rax,8), %xmm2
    
    # Get gamma (v=5)
    movsd 40(%r13,%rax,8), %xmm3
    
    # Load tiny
    movsd -8(%rbp), %xmm4
    
    # rho_max = max(rho, tiny)
    maxsd %xmm4, %xmm1
    
    # c = sqrt(gamma * p / rho_max)
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at appropriate location
    # c[-1] at -16(%rbp), c[0] at -24(%rbp), etc.
    # For cell j, store at -16 - 8*(j+1) = -24 - 8*j
    mov %r15, %rax
    add $1, %rax
    neg %rax
    imul $8, %rax
    sub $16, %rax           # rax = -16 - 8*(j+1)
    movsd %xmm3, (%rbp,%rax,1)
    
    inc %r15
    jmp .compute_c_loop
    
.compute_c_done:
    # Now process each cell i from 0 to n-1
    xor %r15, %r15           # r15 = i
    
.shock_loop:
    cmp %r12, %r15
    jge .shock_done
    
    # Get indices for i-1, i, i+1 in q array
    # index = 7*(cell+1)
    
    mov %r15, %rax
    sub $1, %rax
    add $1, %rax
    imul $7, %rax            # index for cell i-1
    mov %rax, %r8
    
    mov %r15, %rax
    add $1, %rax
    imul $7, %rax            # index for cell i
    mov %rax, %r9
    
    mov %r15, %rax
    add $2, %rax
    imul $7, %rax            # index for cell i+1
    mov %rax, %r10
    
    # Get pressures p[i-1], p[i], p[i+1]
    movsd 32(%r13,%r8,8), %xmm1   # p[i-1]
    movsd 32(%r13,%r9,8), %xmm2   # p[i]
    movsd 32(%r13,%r10,8), %xmm3  # p[i+1]
    
    # pmin = min(p[i-1], p[i], p[i+1])
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1
    movsd %xmm1, -64(%rbp)   # save pmin
    
    # Get velocities u[i-1], u[i+1]
    movsd 8(%r13,%r8,8), %xmm4    # u[i-1]
    movsd 8(%r13,%r10,8), %xmm5   # u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm4, %xmm5
    movsd .LC_half(%rip), %xmm4
    mulsd %xmm4, %xmm5
    movsd %xmm5, -72(%rbp)   # save div
    
    # Get c values from stack
    # c[i-1] at -16 - 8*((i-1)+1) = -16 - 8*i
    # c[i] at -16 - 8*(i+1) = -24 - 8*i
    # c[i+1] at -16 - 8*((i+1)+1) = -32 - 8*i
    
    mov %r15, %rax
    add $1, %rax
    neg %rax
    imul $8, %rax           # -8*(i+1)
    
    movsd -16(%rbp,%rax,1), %xmm6       # c[i-1]
    movsd -24(%rbp,%rax,1), %xmm7       # c[i]
    movsd -32(%rbp,%rax,1), %xmm8       # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    minsd %xmm7, %xmm6
    minsd %xmm8, %xmm6
    movsd %xmm6, -80(%rbp)   # save cmin
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    movsd 32(%r13,%r10,8), %xmm1  # p[i+1]
    movsd 32(%r13,%r8,8), %xmm2   # p[i-1]
    subsd %xmm2, %xmm1
    movsd .LC_half(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # Take absolute value using bit manipulation
    movsd %xmm1, %xmm2
    pand .LC_sign_mask(%rip), %xmm2
    movsd %xmm2, -88(%rbp)   # save grad (absolute value)
    
    # Check conditions:
    # shock[i] = 1 if (grad >= 0.5 * pmin) && (-(0.1 * cmin) >= div)
    
    movsd -64(%rbp), %xmm2   # pmin
    movsd .LC_half(%rip), %xmm3
    mulsd %xmm3, %xmm2      # 0.5 * pmin
    
    movsd -88(%rbp), %xmm3   # grad
    ucomisd %xmm2, %xmm3
    jb .shock_false          # if grad < 0.5*pmin, shock=0
    
    movsd -80(%rbp), %xmm4   # cmin
    movsd .LC_neg_01(%rip), %xmm5
    mulsd %xmm5, %xmm4      # -0.1 * cmin
    
    movsd -72(%rbp), %xmm5   # div
    ucomisd %xmm5, %xmm4
    jb .shock_false          # if -0.1*cmin < div, shock=0
    
    # Both conditions true, shock=1
    mov $1, %rax
    jmp .shock_store
    
.shock_false:
    xor %rax, %rax           # shock=0
    
.shock_store:
    mov %rax, (%r14,%r15,8)
    
    inc %r15
    jmp .shock_loop
    
.shock_done:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_half:
    .double 0.5
.LC_neg_01:
    .double -0.1
.LC_sign_mask:
    .quad 0x7fffffffffffffff
