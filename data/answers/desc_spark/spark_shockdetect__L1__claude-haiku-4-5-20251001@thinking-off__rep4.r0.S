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
    sub $32, %rsp
    
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to primitive state array)
    # xmm0 = tiny (double)
    # rdx = shock (pointer to output array)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    movsd %xmm0, -8(%rbp)    # save tiny on stack
    mov %rdx, %r14           # r14 = shock
    
    # Compute speed of sound for all cells from -1 to n
    # c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    
    mov $-1, %r15            # r15 = j (cell index from -1 to n)
    lea -8(%rbp), %rbx       # rbx points to tiny
    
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
    movsd (%rbx), %xmm4
    
    # rho_max = max(rho, tiny)
    maxsd %xmm4, %xmm1
    
    # c = sqrt(gamma * p / rho_max)
    mulsd %xmm2, %xmm3
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm3
    
    # Store c[j] at appropriate location
    # We'll use stack to store c values: c[-1], c[0], ..., c[n]
    # Stack layout: -8=tiny, -16 to -16-8*(n+2) = c values
    mov %r15, %rax
    add $1, %rax
    mov $-16, %rcx
    sub %rax, %rcx
    imul $8, %rcx
    movsd %xmm3, %rcx(%rbp)
    
    inc %r15
    jmp .compute_c_loop
    
.compute_c_done:
    # Now process each cell i from 0 to n-1
    xor %r15, %r15           # r15 = i
    
.shock_loop:
    cmp %r12, %r15
    jge .shock_done
    
    # Get indices for i-1, i, i+1 in q array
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
    movsd %xmm1, -24(%rbp)   # save pmin
    
    # Get velocities u[i-1], u[i], u[i+1]
    movsd 8(%r13,%r8,8), %xmm4    # u[i-1]
    movsd 8(%r13,%r10,8), %xmm5   # u[i+1]
    
    # div = 0.5 * (u[i+1] - u[i-1])
    subsd %xmm4, %xmm5
    mulsd .LC_half(%rip), %xmm5
    movsd %xmm5, -32(%rbp)   # save div
    
    # Get c values from stack
    mov %r15, %rax
    mov $-16, %rcx
    sub %rax, %rcx
    imul $8, %rcx
    movsd %rcx(%rbp), %xmm6       # c[i-1]
    
    mov %r15, %rax
    add $1, %rax
    mov $-16, %rcx
    sub %rax, %rcx
    imul $8, %rcx
    movsd %rcx(%rbp), %xmm7       # c[i]
    
    mov %r15, %rax
    add $2, %rax
    mov $-16, %rcx
    sub %rax, %rcx
    imul $8, %rcx
    movsd %rcx(%rbp), %xmm8       # c[i+1]
    
    # cmin = min(c[i-1], c[i], c[i+1])
    minsd %xmm7, %xmm6
    minsd %xmm8, %xmm6
    movsd %xmm6, -40(%rbp)   # save cmin
    
    # grad = |0.5 * (p[i+1] - p[i-1])|
    movsd 32(%r13,%r10,8), %xmm1  # p[i+1]
    movsd 32(%r13,%r8,8), %xmm2   # p[i-1]
    subsd %xmm2, %xmm1
    mulsd .LC_half(%rip), %xmm1
    abssd %xmm1, %xmm1
    movsd %xmm1, -48(%rbp)   # save grad
    
    # Check conditions:
    # shock[i] = 1 if (grad >= 0.5 * pmin) && (-(0.1 * cmin) >= div)
    
    movsd -24(%rbp), %xmm2   # pmin
    mulsd .LC_half(%rip), %xmm2   # 0.5 * pmin
    
    movsd -48(%rbp), %xmm3   # grad
    comisd %xmm2, %xmm3
    jb .shock_false          # if grad < 0.5*pmin, shock=0
    
    movsd -40(%rbp), %xmm4   # cmin
    mulsd .LC_neg_01(%rip), %xmm4  # -0.1 * cmin
    
    movsd -32(%rbp), %xmm5   # div
    comisd %xmm5, %xmm4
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
    add $32, %rsp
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

.macro abssd src, dst
    movapd \src, \dst
    mov $0x7fffffffffffffff, %rax
    movq %rax, %xmm9
    pand %xmm9, \dst
.endm
