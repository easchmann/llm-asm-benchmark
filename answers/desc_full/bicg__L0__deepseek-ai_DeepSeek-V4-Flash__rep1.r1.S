    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, (rsp+8) = r

bicg:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r15          # m
    mov    %rsi, %r14          # n
    mov    %rdx, %rbx          # A
    mov    %rcx, %r12          # s
    mov    %r8,  %r13          # q

    # r = *(rsp+16) because: rbp (8) + return (8) = 16
    mov    16(%rbp), %r10      # r

    # --- Initialize s[i] = 0.0 for i = 0..m-1 ---
    xor    %eax, %eax
    test   %r15, %r15
    jle    .Linit_done
    
    # Vectorized initialization
    mov    %r15, %rcx
    shr    $2, %rcx            # m/4
    test   %rcx, %rcx
    je     .Linit_scalar
    
    vxorpd %ymm0, %ymm0, %ymm0
    xor    %edx, %edx          # index for vector loop
.Linit_vec:
    vmovupd %ymm0, (%r12,%rdx,8)
    add    $4, %rdx
    dec    %rcx
    jnz    .Linit_vec
    
    # Scalar tail for initialization
    mov    %rdx, %rax
.Linit_scalar:
    cmp    %rax, %r15
    je     .Linit_done
    vxorpd %xmm1, %xmm1, %xmm1
.Linit_loop:
    movsd  %xmm1, (%r12,%rax,8)
    inc    %rax
    cmp    %rax, %r15
    jne    .Linit_loop
.Linit_done:

    # --- Outer loop over n: i = 0 .. n-1 ---
    xor    %eax, %eax          # i = 0
    test   %r14, %r14
    jle    .Ldone

.Louter:
    mov    %rax, %rcx          # rcx = i
    imul   %r15, %rcx          # i*m
    movsd  (%r10,%rax,8), %xmm4    # r[i]

    # initialize q[i] = 0.0
    vxorpd %xmm5, %xmm5, %xmm5
    movsd  %xmm5, (%r13,%rax,8)

    # --- Inner loop over j = 0..m-1 ---
    xor    %edx, %edx          # j = 0
    test   %r15, %r15
    jle    .Linner_done

    # vectorized main loop (AVX2, process 4 doubles at a time)
    mov    %r15, %r11
    shr    $2, %r11            # m/4
    test   %r11, %r11
    je     .Linner_scalar

    vbroadcastsd %xmm4, %ymm6   # broadcast r[i]
    
    xor    %edx, %edx          # j index for vector loop
    mov    %rcx, %rdi          # save base offset for A
    
.Linner_vec:
    vmovupd (%rbx,%rdi,8), %ymm0   # A[i*m+j .. j+3]
    vmovupd (%r9,%rdx,8), %ymm1    # p[j..j+3]
    vmovupd (%r12,%rdx,8), %ymm2   # s[j..j+3]

    vmulpd  %ymm6, %ymm0, %ymm3    # r[i] * A[i*m+j]
    vaddpd  %ymm3, %ymm2, %ymm2    # s[j] + r[i]*A
    vmovupd %ymm2, (%r12,%rdx,8)

    vmulpd  %ymm0, %ymm1, %ymm1    # A[i*m+j] * p[j]
    vaddpd  %ymm1, %ymm5, %ymm5    # accumulate q[i]

    add    $4, %rdx
    add    $4, %rdi
    dec    %r11
    jnz    .Linner_vec

    # scalar tail (if m % 4 != 0)
    mov    %rdx, %rax          # current j position
.Linner_scalar:
    cmp    %rax, %r15
    je     .Linner_done
    
    # Update rcx to point to correct A position
    mov    %rax, %rcx
    add    %r15, %rcx          # i*m + j (since rcx already has i*m)
    sub    %rdx, %rcx          # adjust
    mov    %rdx, %rcx
    add    %r15, %rcx
    sub    %rdx, %rcx
    
    # Actually simpler: compute A index directly
    mov    %rax, %rcx
    imul   %r15, %rcx          # i*m
    add    %rax, %rcx          # + j  (but this is wrong, should be i*m + j)
    # No, let me redo this properly:
    
.Linner_tail:
    mov    %rax, %rcx          # j
    imul   %r15, %rcx          # i*m (wrong, we need i*m + j)
    # Let me save i separately
    # Actually, we already have i in %rax from outer loop, but we're using rax for j now
    # Let me fix this - use different registers
    
    # Redo inner loop with correct indexing
    
    # OK let me just restart the inner loop code with proper indexing
    jmp    .Linner_redo

.Linner_redo:
    # We'll keep i in %rax, j in %rdx
    xor    %edx, %edx          # j = 0
    mov    %rax, %rcx
    imul   %r15, %rcx          # rcx = i*m
    
    # Vector loop
    mov    %r15, %r11
    shr    $2, %r11
    test   %r11, %r11
    je     .Lscalar_loop
    
    vbroadcastsd %xmm4, %ymm6
    xor    %edx, %edx
.Lvec_loop:
    vmovupd (%rbx,%rcx,8), %ymm0   # A[i*m+j..j+3]
    vmovupd (%r9,%rdx,8), %ymm1    # p[j..j+3]
    vmovupd (%r12,%rdx,8), %ymm2   # s[j..j+3]
    
    vmulpd  %ymm6, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)
    
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    
    add    $4, %rdx
    add    $4, %rcx
    dec    %r11
    jnz    .Lvec_loop
    
.Lscalar_loop:
    cmp    %rdx, %r15
    je     .Lin_done
    
.Lscalar_tail:
    movsd  (%rbx,%rcx,8), %xmm0    # A[i*m+j]
    movsd  (%r9,%rdx,8), %xmm1     # p[j]
    movsd  (%r12,%rdx,8), %xmm2    # s[j]
    
    mulsd  %xmm4, %xmm0            # r[i]*A
    addsd  %xmm0, %xmm2            # s[j] + ...
    movsd  %xmm2, (%r12,%rdx,8)
    
    movsd  (%rbx,%rcx,8), %xmm0    # reload A
    mulsd  %xmm1, %xmm0            # A*p[j]
    addsd  %xmm0, %xmm5            # q[i] += ...
    
    inc    %rdx
    inc    %rcx
    cmp    %rdx, %r15
    jne    .Lscalar_tail
    
.Lin_done:
    movsd  %xmm5, (%r13,%rax,8)
    
    inc    %rax
    cmp    %rax, %r14
    jne    .Louter

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
.size bicg, .-bicg
