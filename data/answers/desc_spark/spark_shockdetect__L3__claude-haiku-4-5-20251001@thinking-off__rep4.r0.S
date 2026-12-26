# x86-64 assembly implementation of spark_shockdetect
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n
# rsi = q
# xmm0 = tiny
# rcx = shock

.globl spark_shockdetect
.p2align 4
spark_shockdetect:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13          # r13 = q
    movsd %xmm0, -8(%rsp)   # save tiny on stack
    sub $8, %rsp
    mov %rcx, %r14          # r14 = shock
    
    # Check if n < 1
    cmp $1, %r12
    jl .end
    
    xor %r15, %r15          # r15 = i (loop counter)
    
.loop_start:
    cmp %r15, %r12
    jle .end
    
    # Process cell i (stored in r15)
    # We need cells i-1, i, i+1
    # Cell index in q: cells are numbered -1 to n, so cell i is at index i+1
    
    # Get cell indices: i-1, i, i+1 (as offsets into q array)
    mov %r15, %rax
    add $1, %rax            # rax = i+1 (index in q for cell i)
    
    # Load pressures for cells i-1, i, i+1
    # Cell i-1: q[7*i]
    mov %r15, %rbx
    imul $7, %rbx
    movsd (%r13, %rbx, 8), %xmm1    # density[i-1]
    movsd 32(%r13, %rbx, 8), %xmm2  # pressure[i-1]
    
    # Cell i: q[7*(i+1)]
    mov %r15, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd (%r13, %rbx, 8), %xmm3    # density[i]
    movsd 32(%r13, %rbx, 8), %xmm4  # pressure[i]
    
    # Cell i+1: q[7*(i+2)]
    mov %r15, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd (%r13, %rbx, 8), %xmm5    # density[i+1]
    movsd 32(%r13, %rbx, 8), %xmm6  # pressure[i+1]
    
    # Load velocities (u component)
    # Cell i-1
    mov %r15, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm7   # u[i-1]
    
    # Cell i
    mov %r15, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm8   # u[i]
    
    # Cell i+1
    mov %r15, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 8(%r13, %rbx, 8), %xmm9   # u[i+1]
    
    # Load gamma values
    # Cell i-1
    mov %r15, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm10  # gamma[i-1]
    
    # Cell i
    mov %r15, %rbx
    add $1, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm11  # gamma[i]
    
    # Cell i+1
    mov %r15, %rbx
    add $2, %rbx
    imul $7, %rbx
    movsd 40(%r13, %rbx, 8), %xmm12  # gamma[i+1]
    
    # Find minimum pressure
    movsd %xmm2, %xmm13    # min_p = p[i-1]
    comisd %xmm4, %xmm13
    jbe .skip_min_p1
    movsd %xmm4, %xmm13
.skip_min_p1:
    comisd %xmm6, %xmm13
    jbe .skip_min_p2
    movsd %xmm6, %xmm13
.skip_min_p2:
    
    # Calculate sound speeds
    movsd -8(%rsp), %xmm0   # load tiny
    
    # Sound speed for i-1: sqrt(gamma[i-1] * p[i-1] / max(rho[i-1], tiny))
    comisd %xmm0, %xmm1
    jae .use_rho_im1
    movsd %xmm0, %xmm1     # use tiny
.use_rho_im1:
    movsd %xmm2, %xmm14
    mulsd %xmm10, %xmm14   # gamma[i-1] * p[i-1]
    divsd %xmm1, %xmm14    # / rho[i-1]
    sqrtsd %xmm14, %xmm14  # sqrt(...)
    
    # Sound speed for i: sqrt(gamma[i] * p[i] / max(rho[i], tiny))
    comisd %xmm0, %xmm3
    jae .use_rho_i
    movsd %xmm0, %xmm3     # use tiny
.use_rho_i:
    movsd %xmm4, %xmm1
    mulsd %xmm11, %xmm1    # gamma[i] * p[i]
    divsd %xmm3, %xmm1     # / rho[i]
    sqrtsd %xmm1, %xmm1    # sqrt(...)
    
    # Sound speed for i+1: sqrt(gamma[i+1] * p[i+1] / max(rho[i+1], tiny))
    comisd %xmm0, %xmm5
    jae .use_rho_ip1
    movsd %xmm0, %xmm5     # use tiny
.use_rho_ip1:
    movsd %xmm6, %xmm3
    mulsd %xmm12, %xmm3    # gamma[i+1] * p[i+1]
    divsd %xmm5, %xmm3     # / rho[i+1]
    sqrtsd %xmm3, %xmm3    # sqrt(...)
    
    # Find minimum sound speed
    movsd %xmm14, %xmm5    # min_cs = cs[i-1]
    comisd %xmm1, %xmm5
    jbe .skip_min_cs1
    movsd %xmm1, %xmm5
.skip_min_cs1:
    comisd %xmm3, %xmm5
    jbe .skip_min_cs2
    movsd %xmm3, %xmm5
.skip_min_cs2:
    
    # Condition 1: 0.5 * |p[i+1] - p[i-1]| >= 0.5 * min_p
    # Simplified: |p[i+1] - p[i-1]| >= min_p
    movsd %xmm6, %xmm0
    subsd %xmm2, %xmm0     # p[i+1] - p[i-1]
    
    # Get absolute value
    movsd %xmm0, %xmm2
    xorpd %xmm1, %xmm1
    comisd %xmm2, %xmm1
    jbe .abs_done
    movsd %xmm1, %xmm0
    subsd %xmm2, %xmm0
.abs_done:
    
    comisd %xmm13, %xmm0
    jb .not_shock           # condition 1 failed
    
    # Condition 2: 0.5 * (u[i+1] - u[i-1]) <= -0.1 * min_cs
    movsd %xmm9, %xmm0
    subsd %xmm7, %xmm0     # u[i+1] - u[i-1]
    mulsd %xmm0, %xmm0     # 0.5 would require dividing by 2, but we compare
    
    # Actually: 0.5 * (u[i+1] - u[i-1]) <= -0.1 * min_cs
    movsd %xmm9, %xmm1
    subsd %xmm7, %xmm1     # u[i+1] - u[i-1]
    movsd $0.5, %xmm2
    mulsd %xmm2, %xmm1     # 0.5 * (u[i+1] - u[i-1])
    
    movsd $-0.1, %xmm2
    mulsd %xmm5, %xmm2     # -0.1 * min_cs
    
    comisd %xmm2, %xmm1
    ja .not_shock           # condition 2 failed
    
    # Both conditions hold: shock[i] = 1
    mov $1, %rax
    mov %rax, (%r14, %r15, 8)
    jmp .next_iter
    
.not_shock:
    mov $0, %rax
    mov %rax, (%r14, %r15, 8)
    
.next_iter:
    add $1, %r15
    jmp .loop_start
    
.end:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
