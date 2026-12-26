.globl spark_shockdetect
spark_shockdetect:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = q
    # rdx = tiny (wait, tiny is double - passed in xmm0)
    # rcx = shock
    
    # Actually, checking the function signature: tiny is double, so it's in rdx as long but needs xmm0
    # Let me re-read: shock is long* (rcx), but where is tiny?
    # void spark_shockdetect(long n, const double *q, double tiny, long *shock)
    # So: rdi=n, rsi=q, xmm0=tiny (double), rcx=shock
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp              # Local storage for tiny
    
    # Save registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = q
    movsd %xmm0, -8(%rsp)      # Save tiny to stack
    mov %rcx, %r15             # r15 = shock
    
    cmp $1, %r12
    jl .Ldone
    
    xor %r8, %r8               # r8 = i (loop counter)
    
.Lloop:
    cmp %r8, %r12
    jge .Ldone
    
    # Process cell i
    # Cell indices in q: cell j uses q[7*(j+1)+offset]
    # For cell i: memory offset is 7*(i+1)*8
    
    mov %r8, %r9               # r9 = i
    lea (%r9,%r9,2), %r9       # r9 = 3*i
    lea (%r9,%r9,2), %r9       # r9 = 9*i = 3*3*i
    
    # Actually simpler: cell i is at offset 7*(i+1)*8 = 56*(i+1)
    mov %r8, %r9
    add $1, %r9                # r9 = i+1 (cell number)
    imul $56, %r9              # r9 = byte offset for cell i
    
    # Offsets for cells i-1, i, i+1
    mov %r9, %r10
    sub $56, %r10              # r10 = offset for cell i-1
    mov %r9, %r11              # r11 = offset for cell i
    lea 56(%r9), %rax          # rax = offset for cell i+1
    
    # Load pressures (field 4, offset 32)
    movsd 32(%r13,%r10), %xmm1
    movsd 32(%r13,%r11), %xmm2
    movsd 32(%r13,%rax), %xmm3
    
    # Min pressure
    movsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4
    
    # Condition 1: |p[i+1] - p[i-1]|/2 >= 0.5*min_p
    subsd %xmm1, %xmm3         # xmm3 = p[i+1] - p[i-1]
    
    movsd %xmm3, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm5, %xmm6         # xmm6 = |p[i+1] - p[i-1]|
    
    movsd .LC0(%rip), %xmm7    # 2.0
    divsd %xmm7, %xmm6         # xmm6 /= 2.0
    
    movsd .LC1(%rip), %xmm7    # 0.5
    mulsd %xmm4, %xmm7         # xmm7 = 0.5 * min_p
    
    comisd %xmm7, %xmm6
    jb .Lno_shock
    
    # Condition 2: (u[i+1] - u[i-1])/2 <= -0.1 * min_cs
    # Load u_x (field 1, offset 8)
    movsd 8(%r13,%r10), %xmm1
    movsd 8(%r13,%rax), %xmm2
    
    subsd %xmm1, %xmm2         # xmm2 = u[i+1] - u[i-1]
    movsd .LC0(%rip), %xmm7
    divsd %xmm7, %xmm2         # xmm2 /= 2.0
    
    # Calculate min sound speed
    # Load for cell i-1
    movsd 0(%r13,%r10), %xmm5  # rho[i-1]
    movsd 40(%r13,%r10), %xmm6 # gamma[i-1]
    movsd 32(%r13,%r10), %xmm7 # p[i-1]
    movsd -8(%rsp), %xmm8      # tiny
    maxsd %xmm8, %xmm5         # rho = max(rho, tiny)
    movsd %xmm6, %xmm9
    mulsd %xmm7, %xmm9         # gamma * p
    divsd %xmm5, %xmm9         # / rho
    sqrtsd %xmm9, %xmm9        # cs[i-1]
    
    # Load for cell i
    movsd 0(%r13,%r11), %xmm5
    movsd 40(%r13,%r11), %xmm6
    movsd 32(%r13,%r11), %xmm7
    maxsd %xmm8, %xmm5
    movsd %xmm6, %xmm10
    mulsd %xmm7, %xmm10
    divsd %xmm5, %xmm10
    sqrtsd %xmm10, %xmm10      # cs[i]
    
    # Load for cell i+1
    movsd 0(%r13,%rax), %xmm5
    movsd 40(%r13,%rax), %xmm6
    movsd 32(%r13,%rax), %xmm7
    maxsd %xmm8, %xmm5
    movsd %xmm6, %xmm11
    mulsd %xmm7, %xmm11
    divsd %xmm5, %xmm11
    sqrtsd %xmm11, %xmm11      # cs[i+1]
    
    # Min cs
    minsd %xmm10, %xmm9
    minsd %xmm11, %xmm9        # xmm9 = min cs
    
    # Check: du/2 <= -0.1 * min_cs
    movsd .LC2(%rip), %xmm10   # -0.1
    mulsd %xmm9, %xmm10        # -0.1 * min_cs
    
    comisd %xmm10, %xmm2
    ja .Lno_shock
    
    # Both conditions met
    mov $1, (%r15,%r8,8)
    jmp .Lnext
    
.Lno_shock:
    mov $0, (%r15,%r8,8)
    
.Lnext:
    inc %r8
    jmp .Lloop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret

.section .rodata
.align 8
.LC0: .double 2.0
.LC1: .double 0.5
.LC2: .double -0.1
