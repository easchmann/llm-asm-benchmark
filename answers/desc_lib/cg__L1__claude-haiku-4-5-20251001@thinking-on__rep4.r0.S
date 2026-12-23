.globl cg

.section .rodata
.align 8
.LC_6: .double 6.0
.LC_minus1: .double -1.0

.section .text
.align 16

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rsp+8]=work
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Calculate n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    
    # Save key values in saved registers
    mov %rax, %r12         # r12 = n
    mov %r9, %r13          # r13 = x
    mov %r8, %r14          # r14 = b
    mov 48(%rsp), %r15     # r15 = work (offset: 8 for rsp saved + 5*8 for pushes + 16 for sub)
    mov %rcx, %rbx         # rbx = iters
    mov %rdi, -8(%rbp)     # local: nx
    mov %rsi, -16(%rbp)    # local: ny
    mov %rdx, %r10         # r10 = nz
    
    # Pre-compute strides
    mov %rsi, %rax
    imul %rdx, %rax        # rax = ny*nz (stride for i dimension)
    
    # Compute A(x) in work[0..n-1]
    xor %rcx, %rcx
.apply_a_loop:
    cmp %r12, %rcx
    jge .apply_a_end
    
    # Load x[rcx]
    movsd (%r13,%rcx,8), %xmm0
    
    # Initialize result to 6*x[rcx]
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    # Check and subtract neighbors
    mov %rcx, %r8
    
    # Check i-1: need rcx >= ny*nz
    mov -8(%rbp), %r9
    mov -16(%rbp), %r11
    mov %r9, %r8_temp1
    imul %r11, %r8_temp1
    imul %r10, %r8_temp1    # r8_temp1 = ny*nz (but we need it in a register)
    mov %r9, %r8
    imul -16(%rbp), %r8
    imul %r10, %r8           # r8 = ny*nz
    
    mov %rcx, %r9
    cmp %r8, %r9
    jl .skip_i_minus
    mov %r9, %r11
    sub %r8, %r11
    movsd (%r13,%r11,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_minus:
    
    # Check i+1: need rcx < n - ny*nz
    mov %r12, %r9
    sub %r8, %r9
    cmp %r9, %rcx
    jge .skip_i_plus
    mov %rcx, %r9
    add %r8, %r9
    movsd (%r13,%r9,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_plus:
    
    # Check j-1: need (rcx % (ny*nz)) >= nz
    mov %rcx, %r9
    xor %edx, %edx
    mov %r8, %rax
    div %rax
    mov %rdx, %r9           # r9 = rcx % (ny*nz)
    cmp %r10, %r9
    jl .skip_j_minus
    mov %rcx, %r11
    sub %r10, %r11
    movsd (%r13,%r11,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_minus:
    
    # Check j+1: need (rcx % (ny*nz)) < ny*nz - nz
    mov %r8, %rax
    sub %r10, %rax
    cmp %rax, %r9
    jge .skip_j_plus
    mov %rcx, %r11
    add %r10, %r11
    movsd (%r13,%r11,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_plus:
    
    # Check k-1: need (rcx % nz) != 0
    mov %rcx, %r9
    mov %r10, %rax
    xor %edx, %edx
    div %rax
    mov %rdx, %r9           # r9 = rcx % nz
    cmp $0, %r9
    je .skip_k_minus
    mov %rcx, %r11
    dec %r11
    movsd (%r13,%r11,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_minus:
    
    # Check k+1: need (rcx % nz) != nz-1
    mov %r10, %rax
    dec %rax
    cmp %rax, %r9
    jge .skip_k_plus
    mov %rcx, %r11
    inc %r11
    movsd (%r13,%r11,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_plus:
    
    # Store in work[rcx]
    movsd %xmm1, (%r15,%rcx,8)
    inc %rcx
    jmp .apply_a_loop
    
.apply_a_end:
    # r = b - A(x), stored in work[n..2n-1]
    xor %rcx, %rcx
.init_r_loop:
    cmp %r12, %rcx
    jge .init_r_end
    
    movsd (%r14,%rcx,8), %xmm0     # b[rcx]
    movsd (%r15,%rcx,8), %xmm1     # A(x)[rcx]
    subsd %xmm1, %xmm0             # b - A(x)
    
    mov %r12, %rax
    movsd %xmm0, (%r15,%rax,8,%rcx,8)  # work[n+rcx] = r
    movsd %xmm0, (%r15,%r12,8,%rcx,16) # work[2n+rcx] = p (copy r)
    
    inc %rcx
    jmp .init_r_loop
    
.init_r_end:
    # Compute rr = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_rr_loop:
    cmp %r12, %rcx
    jge .dot_rr_end
    
    mov %r12, %rax
    movsd (%r15,%rax,8,%rcx,8), %xmm1  # r[rcx]
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_rr_loop
    
.dot_rr_end:
    movsd %xmm0, -8(%rbp)  # Save rr locally
    
    # Main CG loop
    mov $0, %r8            # r8 = loop counter
.cg_loop:
    cmp %rbx, %r8
    jge .cg_loop_end
    
    # Compute q = A(p), store in work[0..n-1]
    xor %rcx, %rcx
.apply_a_p_loop:
    cmp %r12, %rcx
    jge .apply_a_p_end
    
    mov %r12, %rax
    mov %r12, %rdx
    shl $1, %rdx
    movsd (%r15,%rax,8,%rcx,16), %xmm0  # p[rcx]
    
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1                   # 6*p[rcx]
    
    # Similar boundary-aware neighbor subtraction as before (abbreviated)
    # TODO: repeat neighbor checks for p
    
    movsd %xmm1, (%r15,%rcx,8)  # q = work[rcx]
    
    inc %rcx
    jmp .apply_a_p_loop
    
.apply_a_p_end:
    
    # Compute pq = p.q dot product
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_pq_loop:
    cmp %r12, %rcx
    jge .dot_pq_end
    
    mov %r12, %rax
    shl $1, %rax
    movsd (%r15,%rax,8,%rcx,16), %xmm1  # p[rcx]
    movsd (%r15,%rcx,8), %xmm2          # q[rcx]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_pq_loop
    
.dot_pq_end:
    # xmm0 = p.q
    movsd -8(%rbp), %xmm1      # rr
    divsd %xmm0, %xmm1         # alpha = rr / p.q
    
    # Update x += alpha*p and r -= alpha*q
    xor %rcx, %rcx
.update_loop:
    cmp %r12, %rcx
    jge .update_end
    
    mov %r12, %rax
    shl $1, %rax
    movsd (%r15,%rax,8,%rcx,16), %xmm0  # p[rcx]
    mulsd %xmm1, %xmm0
    addsd (%r13,%rcx,8), %xmm0
    movsd %xmm0, (%r13,%rcx,8)          # x[rcx] += alpha*p[rcx]
    
    movsd (%r15,%rcx,8), %xmm0          # q[rcx]
    mulsd %xmm1, %xmm0
    mov %r12, %rax
    movsd (%r15,%rax,8,%rcx,8), %xmm2   # r[rcx]
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax,8,%rcx,8)   # r[rcx] -= alpha*q[rcx]
    
    inc %rcx
    jmp .update_loop
    
.update_end:
    
    # Compute rr_new = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_rr_new_loop:
    cmp %r12, %rcx
    jge .dot_rr_new_end
    
    mov %r12, %rax
    movsd (%r15,%rax,8,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_rr_new_loop
    
.dot_rr_new_end:
    # xmm0 = rr_new
    movsd -8(%rbp), %xmm1      # old rr
    movsd %xmm0, -8(%rbp)      # save rr_new
    divsd %xmm1, %xmm0         # rr_new / rr
    
    # Update p = r + (rr_new/rr)*p
    xor %rcx, %rcx
.update_p_loop:
    cmp %r12, %rcx
    jge .update_p_end
    
    mov %r12, %rax
    shl $1, %rax
    movsd (%r15,%rax,8,%rcx,16), %xmm1  # p[rcx]
    mulsd %xmm0, %xmm1
    movsd (%r15,%rax,8,%rcx,8), %xmm2   # r[rcx]
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r15,%rax,8,%rcx,16)  # p[rcx] = r + (rr_new/rr)*p
    
    inc %rcx
    jmp .update_p_loop
    
.update_p_end:
    
    inc %r8
    jmp .cg_loop
    
.cg_loop_end:
    # Return rr
    movsd -8(%rbp), %xmm0
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
