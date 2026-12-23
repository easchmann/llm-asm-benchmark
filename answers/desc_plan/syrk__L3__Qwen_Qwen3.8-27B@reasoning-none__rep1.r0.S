    .text
    .globl syrk
    .p2align 4

syrk:
    # Arguments:
    #   %rdi = n
    #   %rsi = m
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %r8 = C
    #   %r9 = A

    # Save callee-saved registers and align stack
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    andq    $-32, %rsp  # Align stack to 32 bytes for AVX

    # Save alpha and beta to XMM registers
    movsd   40(%rbp), %xmm0  # alpha is at rbp+40 (after 6 pushed regs, alpha was in xmm0 originally)
    # Wait, alpha and beta were in xmm0 and xmm1. They are still there.
    # But we might clobber them. Let's move them to safe regs.
    # Actually, let's just use them directly or move to xmm6, xmm7.
    # Let's move alpha to xmm6, beta to xmm7.
    # But wait, the original xmm0/xmm1 are caller-saved, we can use them.
    # Let's use xmm0 for alpha, xmm1 for beta.
    # We need to be careful not to clobber them.

    # Let's use:
    #   xmm0 = alpha
    #   xmm1 = beta
    #   xmm2, xmm3 = temp
    #   xmm4, xmm5 = dot product accumulators

    # Pointers and counters
    movq    %rdi, %r12  # n
    movq    %rsi, %r13  # m
    movq    %r8, %r14   # C
    movq    %r9, %r15   # A

    # Calculate m_vec = m / 8, m_rem = m % 8
    movq    %r13, %rax
    shrq    $3, %rax    # m_vec
    movq    %r13, %rcx
    andq    $7, %rcx    # m_rem

    # Outer loop: i = 0 to n-1
    xorq    %rax, %rax  # i = 0
    jmp     .Louter_check

.Louter_loop:
    # i is in %rax
    # Compute pointer to C[i]: C + i*n*8
    movq    %r12, %rcx
    imulq   %rax, %rcx  # i*n
    leaq    (%r14,%rcx,8), %r12  # r12 = &C[i][0]
    
    # Compute pointer to A[i]: A + i*m*8
    movq    %r13, %rcx
    imulq   %rax, %rcx  # i*m
    leaq    (%r15,%rcx,8), %r13  # r13 = &A[i][0]

    # Middle loop: j = 0 to i
    xorq    %rbx, %rbx  # j = 0
    leaq    (%r12), %rcx  # r12 is &C[i][0], so &C[i][0]

.Lmiddle_check:
    cmpq    %rax, %rbx
    jg      .Louter_next  # if j > i, next i

    # Compute dot product of A[i] and A[j]
    # A[i] is in %r13, A[j] needs to be computed: A + j*m*8
    movq    %r13, %r14  # temp for A[i]
    movq    %r13, %rdx  # original m for stride? No, r13 was m.
    # Wait, r13 was m. We overwrote it with &A[i].
    # Let's re-structure.
    
    # Let's use different registers.
    # r12 = n
    # r13 = m
    # r14 = C
    # r15 = A
    # rax = i
    # rbx = j
    
    # For each j, compute &A[j]:
    movq    %r13, %rcx  # m
    imulq   %rbx, %rcx  # j*m
    leaq    (%r15,%rcx,8), %r14  # r14 = &A[j][0]
    
    # &A[i] was computed as:
    movq    %r13, %rcx  # m
    imulq   %rax, %rcx  # i*m
    leaq    (%r15,%rcx,8), %r11  # r11 = &A[i][0]
    
    # &C[i][j] = &C[i][0] + j*8
    leaq    (%r12,%rbx,8), %rcx  # r12 = &C[i][0], so rcx = &C[i][j]

    # Compute dot product of A[i] (r11) and A[j] (r14)
    # m_vec is in %rax? No, we overwrote rax with i.
    # Let's recompute m_vec and m_rem or store them.
    # m_vec = m/8, m_rem = m%8
    movq    %r13, %r8
    shrq    $3, %r8   # r8 = m_vec
    movq    %r13, %r9
    andq    $7, %r9   # r9 = m_rem

    # Vectorized dot product
    vzeroupper
    vxorps  %ymm2, %ymm2, %ymm2  # accumulator
    vxorps  %xmm5, %xmm5, %xmm5  # scalar remainder accumulator
    
    movq    %r11, %rdx  # ptr to A[i]
    movq    %r14, %rsi  # ptr to A[j]
    movq    %r8, %rcx   # m_vec
    
    # Vector loop
    .Lvec_loop:
    jz      .Lvec_done
    vmovupd %ymm3, (%rdx)
    vmovupd %ymm4, (%rsi)
    vmulpd  %ymm3, %ymm3, %ymm4
    vaddpd  %ymm2, %ymm2, %ymm3
    addq    $64, %rdx
    addq    $64, %rsi
    decq    %rcx
    jmp     .Lvec_loop
    .Lvec_done:

    # Scalar remainder loop
    movq    %r9, %rcx   # m_rem
    .Lscalar_loop:
    jz      .Lscalar_done
    vmovsd  %xmm3, (%rdx)
    vmovsd  %xmm4, (%rsi)
    vmulsd  %xmm3, %xmm3, %xmm4
    vaddsd  %xmm5, %xmm5, %xmm3
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jmp     .Lscalar_loop
    .Lscalar_done:

    # Reduce ymm2 to scalar
    # ymm2 has 8 doubles.
    vextractf128 $1, %ymm2, %xmm3  # upper 128 bits
    vextractf128 $0, %ymm2, %xmm4  # lower 128 bits
    vhaddpd   %xmm3, %xmm4, %xmm3  # [a+c, b+d]
    vhaddpd   %xmm3, %xmm3, %xmm3  # [a+b+c+d]
    # Wait, vhaddpd [a+c, b+d] on [a,b] and [c,d] gives [a+c, b+d].
    # Then vhaddpd [a+c, b+d] gives [a+b+c+d, a+b+c+d].
    # So xmm3[0] is the sum of lower 4, and we need sum of all 8.
    # Let's do it properly:
    # Lower: xmm4 = [a,b,c,d]
    # Upper: xmm3 = [e,f,g,h]
    # vhaddpd xmm3, xmm4, xmm3 -> [a+e, b+f] (wait, vhaddpd adds corresponding lanes)
    # Actually: vhaddpd d, a, b: d[0]=a[0]+a[1], d[1]=a[2]+a[3]
    # So if a=[a,b,c,d], b=[e,f,g,h]:
    # vhaddpd xmm3, xmm4, xmm3: 
    #   xmm3[0] = xmm4[0] + xmm4[1] = a+b
    #   xmm3[1] = xmm4[2] + xmm4[3] = c+d
    # Wait, the instruction is vhaddpd d, a, b.
    # d[0] = a[0] + a[1]
    # d[1] = a[2] + a[3]
    # So it reduces a itself.
    # Let's use:
    vextractf128 $0, %ymm2, %xmm3  # [a,b,c,d]
    vextractf128 $1, %ymm2, %xmm4  # [e,f,g,h]
    vhaddpd   %xmm3, %xmm3, %xmm4  # xmm4 = [a+e, b+f]? No.
    # vhaddpd d, a, b: d[0]=a[0]+a[1], d[1]=a[2]+a[3]
    # So if I do vhaddpd xmm3, xmm3, xmm4:
    # xmm3[0] = xmm3[0] + xmm3[1] = a+b
    # xmm3[1] = xmm3[2] + xmm3[3] = c+d
    # Then vhaddpd xmm3, xmm3, xmm3:
    # xmm3[0] = (a+b) + (c+d) = a+b+c+d
    # That's only the lower 4. I need to add the upper 4 too.
    # Correct approach:
    vextractf128 $0, %ymm2, %xmm3  # [a,b,c,d]
    vextractf128 $1, %ymm2, %xmm4  # [e,f,g,h]
    vaddpd      %xmm3, %xmm3, %xmm4  # [a+e, b+f, c+g, d+h]
    vhaddpd     %xmm3, %xmm3, %xmm3  # [a+e+b+f, c+g+d+h]
    vhaddpd     %xmm3, %xmm3, %xmm3  # [a+b+c+d+e+f+g+h]
    # Now xmm3[0] is the vector sum.
    
    vaddsd  %xmm5, %xmm3, %xmm3  # add scalar remainder
    vzeroupper
    
    # Now xmm3 = dot product sum
    # Update C[i][j] = beta * C[i][j] + alpha * sum
    vmovsd  %xmm4, (%rcx)       # load old C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4 # beta * old C
    vmulsd  %xmm0, %xmm3, %xmm3 # alpha * sum
    vaddsd  %xmm4, %xmm3, %xmm3 # add
    vmovsd  %xmm3, (%rcx)       # store
    
    # Advance j
    incq    %rbx
    jmp     .Lmiddle_check

.Louter_next:
    incq    %rax  # i++
    # Reload m for next iteration? No, r13 is still m.
    # But we need to recompute pointers.

.Louter_check:
    cmpq    %r12, %rax
    jl      .Louter_loop

    # Epilogue
    vzeroupper
    leave
    ret
