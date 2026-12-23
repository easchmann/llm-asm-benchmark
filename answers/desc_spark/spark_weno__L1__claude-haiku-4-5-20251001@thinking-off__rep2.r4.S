.globl spark_weno

.section .rodata
.align 32
const_13_12: .double 1.0833333333333333
const_1_4: .double 0.25
const_1_6: .double 0.16666666666666666
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
const_7: .double 7.0
const_11: .double 11.0
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1: .double 1.0
const_eps: .double 1.0e-36

.text
spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # flat
    movsd %xmm0, -8(%rbp)    # smalldens
    movsd %xmm1, -16(%rbp)   # smallpres
    mov %rcx, %r15           # qm
    mov %r8, %r10            # qp
    
    xor %r11, %r11           # i = 0
    
.loop_i:
    cmp %r12, %r11
    jge .done
    
    # Load flat[i]
    movsd (%r14,%r11,8), %xmm14
    
    xor %r10d, %r10d         # v = 0
    
.loop_v:
    cmp $7, %r10d
    jge .next_i
    
    # Load stencil values: s0, s1, s2, s3, s4 from cells i-2, i-1, i, i+1, i+2
    # Cell j is at memory index 7*(j+2)+v
    # For cell i-2: 7*i+v, i-1: 7*(i+1)+v, i: 7*(i+2)+v, i+1: 7*(i+3)+v, i+2: 7*(i+4)+v
    
    mov %r11, %rax
    imul $7, %rax            # 7*i
    add %r10, %rax           # 7*i + v
    movsd (%r13,%rax,8), %xmm0   # s0 = q[7*i+v]
    
    mov %r11, %rax
    add $1, %rax
    imul $7, %rax            # 7*(i+1)
    add %r10, %rax           # 7*(i+1) + v
    movsd (%r13,%rax,8), %xmm1   # s1 = q[7*(i+1)+v]
    
    mov %r11, %rax
    add $2, %rax
    imul $7, %rax            # 7*(i+2)
    add %r10, %rax           # 7*(i+2) + v
    movsd (%r13,%rax,8), %xmm2   # s2 = q[7*(i+2)+v]
    
    mov %r11, %rax
    add $3, %rax
    imul $7, %rax            # 7*(i+3)
    add %r10, %rax           # 7*(i+3) + v
    movsd (%r13,%rax,8), %xmm3   # s3 = q[7*(i+3)+v]
    
    mov %r11, %rax
    add $4, %rax
    imul $7, %rax            # 7*(i+4)
    add %r10, %rax           # 7*(i+4) + v
    movsd (%r13,%rax,8), %xmm4   # s4 = q[7*(i+4)+v]
    
    # Compute b1: 13/12 * (s0 - 2*s1 + s2)^2 + 1/4 * (s0 - 4*s1 + 3*s2)^2
    movsd %xmm0, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5      # (s0 - 2*s1 + s2)^2
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd %xmm0, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm5
    movsd const_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm5
    mulsd %xmm5, %xmm5      # (s0 - 4*s1 + 3*s2)^2
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -24(%rbp)  # b1
    
    # Compute b2: 13/12 * (s1 - 2*s2 + s3)^2 + 1/4 * (s1 - s3)^2
    movsd %xmm1, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd %xmm1, %xmm5
    subsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -32(%rbp)  # b2
    
    # Compute b3: 13/12 * (s2 - 2*s3 + s4)^2 + 1/4 * (3*s2 - 4*s3 + s4)^2
    movsd %xmm2, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_13_12(%rip), %xmm6
    mulsd %xmm5, %xmm6
    
    movsd const_3(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm5, %xmm5
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, -40(%rbp)  # b3
    
    # Compute tau = |b1 - b3|
    movsd -24(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    subsd %xmm6, %xmm5
    # Use abs via bit manipulation
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm5, -48(%rbp)  # tau
    
    # Compute c1, c2, c3: c_k = 1 + tau / (b_k + eps)
    movsd -24(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd const_1(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -56(%rbp)  # c1
    
    movsd -32(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd const_1(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -64(%rbp)  # c2
    
    movsd -40(%rbp), %xmm5
    addsd const_eps(%rip), %xmm5
    movsd -48(%rbp), %xmm6
    divsd %xmm5, %xmm6
    movsd const_1(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -72(%rbp)  # c3
    
    # Right face: a_k = d_k * c_k with (d1, d2, d3) = (0.1, 0.6, 0.3)
    movsd const_0_1(%rip), %xmm5
    movsd -56(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -80(%rbp)   # a1
    
    movsd const_0_6(%rip), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -88(%rbp)   # a2
    
    movsd const_0_3(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)   # a3
    
    # Sum of a_k
    movsd -80(%rbp), %xmm5
    addsd -88(%rbp), %xmm5
    addsd -96(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)  # sum_a
    
    # w_k = a_k / sum_a for right face
    movsd -80(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -104(%rbp)  # w1
    
    movsd -88(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)  # w2
    
    movsd -96(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)  # w3
    
    # Right face interpolation
    movsd const_2(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd const_7(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd const_11(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -104(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -128(%rbp)  # r accumulator
    
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6      # -s1
    movsd const_5(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    movsd const_2(%rip), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm6
    movsd const_1_6(%rip), %xmm5
    mulsd %xmm5, %xmm6
    movsd -112(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    movsd -128(%rbp), %xmm7
    addsd %xmm5, %xmm7
    movsd %xmm7, -128(%rbp)
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -128(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -128(%rbp)  # r final
    
    # Apply flatness: r = f*r + (1-f)*s2
    movsd -128(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd const_1(%rip), %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -128(%rbp)
    
    # Left face: a_k = d_k * c_k with (d1, d2, d3) = (0.3, 0.6, 0.1)
    movsd const_0_3(%rip), %xmm5
    movsd -56(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -80(%rbp)
    
    movsd const_0_6(%rip), %xmm5
    movsd -64(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -88(%rbp)
    
    movsd const_0_1(%rip), %xmm5
    movsd -72(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd %xmm6, -96(%rbp)
    
    movsd -80(%rbp), %xmm5
    addsd -88(%rbp), %xmm5
    addsd -96(%rbp), %xmm5
    movsd %xmm5, -144(%rbp)
    
    movsd -80(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -104(%rbp)
    
    movsd -88(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -112(%rbp)
    
    movsd -96(%rbp), %xmm6
    movsd -144(%rbp), %xmm5
    divsd %xmm5, %xmm6
    movsd %xmm6, -120(%rbp)
    
    # Left face interpolation
    movsd %xmm0, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6      # -s0
    movsd const_5(%rip), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm6
    movsd const_2(%rip), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm6
    movsd const_1_6(%rip), %xmm5
    mulsd %xmm5, %xmm6
    movsd -104(%rbp), %xmm5
    mulsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)  # l accumulator
    
    movsd const_2(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd const_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -112(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -136(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -136(%rbp)
    
    movsd const_11(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd const_7(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    movsd const_2(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    movsd const_1_6(%rip), %xmm6
    mulsd %xmm6, %xmm5
    movsd -120(%rbp), %xmm6
    mulsd %xmm5, %xmm6
    movsd -136(%rbp), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, -136(%rbp)  # l final
    
    # Apply flatness: l = f*l + (1-f)*s2
    movsd -136(%rbp), %xmm5
    mulsd %xmm14, %xmm5
    movsd const_1(%rip), %xmm6
    subsd %xmm14, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -136(%rbp)
    
    # Monotonicity check: if (r - s2) * (s2 - l) <= 0 then r = s2, l = s2
    movsd -128(%rbp), %xmm5
    subsd %xmm2, %xmm5      # r - s2
    movsd %xmm2, %xmm6
    movsd -136(%rbp), %xmm7
    subsd %xmm7, %xmm6      # s2 - l
    mulsd %xmm6, %xmm5      # (r - s2) * (s2 - l)
    
    xorpd %xmm6, %xmm6
    cmpsd $2, %xmm5, %xmm6  # CMPLE_OQ: if <= 0, set all bits
    movmskpd %xmm6, %eax
    test %eax, %eax
    jz .no_clip
    
    movsd %xmm2, -128(%rbp)
    movsd %xmm2, -136(%rbp)
    
.no_clip:
    # Store results: qp[7*i+v] and qm[7*i+v]
    mov %r11, %rax
    imul $7, %rax
    add %r10, %rax           # 7*i + v
    
    movsd -128(%rbp), %xmm5
    movsd %xmm5, (%r8,%rax,8)    # qp[7*i+v]
    
    movsd -136(%rbp), %xmm5
    movsd %xmm5, (%r15,%rax,8)   # qm[7*i+v]
    
    inc %r10d
    jmp .loop_v
    
.next_i:
    # Apply density and pressure floors
    mov %r11, %rax
    imul $7, %rax            # 7*i
    
    # qp[7*i + 0] = density
    movsd (%r8,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r8,%rax,8)
    
    # qm[7*i + 0] = density
    movsd (%r15,%rax,8), %xmm5
    movsd -8(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rax,8)
    
    # qp[7*i + 4] = pressure (offset by 4 elements = 32 bytes)
    mov %rax, %rcx
    add $4, %rcx
    movsd (%r8,%rcx,8), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r8,%rcx,8)
    
    # qm[7*i + 4] = pressure
    movsd (%r15,%rcx,8), %xmm5
    movsd -16(%rbp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r15,%rcx,8)
    
    inc %r11
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
