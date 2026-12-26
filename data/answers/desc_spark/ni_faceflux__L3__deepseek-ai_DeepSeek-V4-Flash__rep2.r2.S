.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp
    
    # Save arguments in callee-saved registers
    movq  %rdi, %r15           # n
    movq  %rsi, %r14           # q
    movq  %rdx, %rbx           # shock
    movl  %ecx, %r13d          # hybrid
    movsd %xmm0, %xmm8         # tiny
    movsd %xmm1, %xmm9         # smalldens
    movsd %xmm2, %xmm10        # smallpres
    movsd %xmm3, %xmm11        # cvisc
    movq  %r8, %r12            # flux
    
    # Compute n+2 in r9
    movq  %r15, %r9
    addq  $2, %r9
    
    # Allocate stack space:
    # coeff:   (n+2)*8
    # right:   (n+2)*56
    # left:    (n+2)*56
    # total:   (n+2)*120
    
    movq  %r9, %rax
    imulq $120, %rax
    subq  %rax, %rsp
    movq  %rsp, %r8            # r8 = stack base (coeff pointer)
    
    # Layout:
    # coeff:  r8
    # right:  r8 + (n+2)*8
    # left:   r8 + (n+2)*64
    
    movq  %r9, %rax
    shlq  $3, %rax
    leaq  (%r8,%rax), %r10     # r10 = right states pointer
    movq  %r9, %rax
    imulq $64, %rax
    leaq  (%r8,%rax), %r11     # r11 = left states pointer
    
    # =============== STEP 1: Flattening ===============
    # Loop c from -1 to n, compute coeff[c+1]
    movq  $-1, %rax            # c
.Lflatten_loop:
    cmpq  %r15, %rax
    jg    .Lflatten_done
    
    # compute cell index for c: ci = c+3
    movq  %rax, %rdx
    addq  $3, %rdx             # ci = c+3
    
    # Load p(c+1) = q[7*(ci+1)+4]
    movq  %rdx, %rsi
    incq  %rsi
    imulq $7, %rsi
    addq  $4, %rsi
    movsd (%r14,%rsi,8), %xmm0
    # Load p(c-1) = q[7*(ci-1)+4]
    movq  %rdx, %rsi
    decq  %rsi
    imulq $7, %rsi
    addq  $4, %rsi
    movsd (%r14,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0   # d = |p(c+1)-p(c-1)|
    movsd %xmm0, %xmm12            # save d
    
    # Load p(c+2) = q[7*(ci+2)+4]
    movq  %rdx, %rsi
    addq  $2, %rsi
    imulq $7, %rsi
    addq  $4, %rsi
    movsd (%r14,%rsi,8), %xmm0
    # Load p(c-2) = q[7*(ci-2)+4]
    movq  %rdx, %rsi
    subq  $2, %rsi
    imulq $7, %rsi
    addq  $4, %rsi
    movsd (%r14,%rsi,8), %xmm1
    subsd %xmm1, %xmm0
    andpd .Labs_mask(%rip), %xmm0   # |p(c+2)-p(c-2)|
    maxsd .L1e99(%rip), %xmm0       # max with 1e-99
    movsd %xmm12, %xmm1
    divsd %xmm0, %xmm1              # b = d / denom
    movsd %xmm1, %xmm13            # save b
    
    # Compute z = d / (gamma * p(c))
    movq  %rdx, %rsi
    imulq $7, %rsi
    movsd 32(%r14,%rsi,8), %xmm0   # p(c)
    movsd 40(%r14,%rsi,8), %xmm1   # gamma
    mulsd %xmm1, %xmm0
    movsd %xmm12, %xmm1
    divsd %xmm0, %xmm1             # z
    movsd %xmm1, %xmm14            # save z
    
    # Check u(c+1) < u(c)
    movq  %rdx, %rsi
    imulq $7, %rsi
    movsd 8(%r14,%rsi,8), %xmm0    # u(c)
    movq  %rdx, %rsi
    incq  %rsi
    imulq $7, %rsi
    movsd 8(%r14,%rsi,8), %xmm1    # u(c+1)
    ucomisd %xmm0, %xmm1
    jae  .Lflatten_coeff1
    
    # u(c+1) < u(c): compute coefficient
    # term1 = clamp((0.85-b)/0.10, 0, 1)
    movsd .Lp85(%rip), %xmm0
    subsd %xmm13, %xmm0
    divsd .Lp10(%rip), %xmm0
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, %xmm15
    
    # term2 = min((0.75-z)/0.50, 1)
    movsd .Lp75(%rip), %xmm0
    subsd %xmm14, %xmm0
    divsd .Lp50(%rip), %xmm0
    movsd .Lone(%rip), %xmm1
    minsd %xmm1, %xmm0
    
    # coeff = min(max(term1, term2), 1)
    maxsd %xmm0, %xmm15
    movsd .Lone(%rip), %xmm0
    minsd %xmm0, %xmm15
    jmp .Lflatten_store
    
.Lflatten_coeff1:
    movsd .Lone(%rip), %xmm15
    
.Lflatten_store:
    movq  %rax, %rsi
    incq  %rsi                  # c+1
    movsd %xmm15, (%r8,%rsi,8)  # coeff[c+1]
    
    incq  %rax
    jmp .Lflatten_loop
.Lflatten_done:

    # =============== STEP 2: Reconstruction ===============
    # For each cell c = -1..n, for each of 7 variables
    # Compute left and right face values
    # Store in left_states and right_states arrays
    # Both have (n+2)*7 doubles, indexed [cell+1][var]
    
    movq  $-1, %rax            # c
.Lrecon_cell_loop:
    cmpq  %r15, %rax
    jg    .Lrecon_done
    
    # Load coeff for this cell
    movq  %rax, %rdx
    incq  %rdx                 # c+1
    movsd (%r8,%rdx,8), %xmm7  # coeff
    
    # Compute base offset for this cell in q: 7*(c+3) = 7c+21
    movq  %rax, %rdx
    addq  $3, %rdx             # c+3
    imulq $7, %rdx             # 7*(c+3)
    
    # For each variable v = 0..6
    xorl  %esi, %esi           # v
.Lrecon_var_loop:
    cmpl  $7, %esi
    jge   .Lrecon_var_done
    
    # Load s0..s4 = q[7*(c-2..c+2)+v]
    # offset for cell c-2: 7*(c+1) = 7c+7
    # offset for cell c-1: 7*(c+2) = 7c+14
    # offset for cell c:   7*(c+3) = 7c+21
    # offset for cell c+1: 7*(c+4) = 7c+28
    # offset for cell c+2: 7*(c+5) = 7c+35
    
    movq  %rdx, %rdi          # base offset (7c+21)
    subq  $14, %rdi
    addq  %rsi, %rdi          # 7c+7+v
    movsd (%r14,%rdi,8), %xmm0  # s0
    
    movq  %rdx, %rdi
    subq  $7, %rdi
    addq  %rsi, %rdi          # 7c+14+v
    movsd (%r14,%rdi,8), %xmm1  # s1
    
    movq  %rdx, %rdi
    addq  %rsi, %rdi          # 7c+21+v
    movsd (%r14,%rdi,8), %xmm2  # s2
    
    movq  %rdx, %rdi
    addq  $7, %rdi
    addq  %rsi, %rdi          # 7c+28+v
    movsd (%r14,%rdi,8), %xmm3  # s3
    
    movq  %rdx, %rdi
    addq  $14, %rdi
    addq  %rsi, %rdi          # 7c+35+v
    movsd (%r14,%rdi,8), %xmm4  # s4
    
    # Save s0-s4 in memory? Use xmm registers carefully
    # We have xmm0-s0, xmm1-s1, xmm2-s2, xmm3-s3, xmm4-s4
    # Save xmm7-coeff, use xmm5, xmm6, xmm12, xmm13, xmm14, xmm15 temporaries
    
    # Compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2
    # term1 = s0-2s1+s2
    movapd %xmm1, %xmm5
    addpd  %xmm5, %xmm5        # 2s1
    movapd %xmm0, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm2, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    
    # term2 = s0-4s1+3s2
    movapd %xmm1, %xmm5
    addpd  %xmm5, %xmm5
    addpd  %xmm5, %xmm5        # 4s1
    movapd %xmm0, %xmm14
    subsd  %xmm5, %xmm14
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5        # 3s2
    addsd  %xmm5, %xmm14
    mulsd  %xmm14, %xmm14
    mulsd  .L1_4(%rip), %xmm14
    addsd  %xmm6, %xmm14       # b1
    movsd  %xmm14, %xmm12      # save b1
    
    # Compute b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2
    # term1 = s1-2s2+s3
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5        # 2s2
    movapd %xmm1, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm3, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    
    # term2 = s1-s3
    movapd %xmm1, %xmm5
    subsd  %xmm3, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  .L1_4(%rip), %xmm5
    addsd  %xmm6, %xmm5       # b2
    movsd  %xmm5, %xmm13      # save b2
    
    # Compute b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2
    # term1 = s2-2s3+s4
    movapd %xmm3, %xmm5
    addsd  %xmm3, %xmm5        # 2s3
    movapd %xmm2, %xmm6
    subsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6
    mulsd  %xmm6, %xmm6
    mulsd  .L13_12(%rip), %xmm6
    
    # term2 = 3s2-4s3+s4
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5
    addsd  %xmm2, %xmm5        # 3s2
    movapd %xmm3, %xmm14
    addsd  %xmm3, %xmm14
    addsd  %xmm3, %xmm14
    addsd  %xmm3, %xmm14       # 4s3
    subsd  %xmm14, %xmm5
    addsd  %xmm4, %xmm5
    mulsd  %xmm5, %xmm5
    mulsd  .L1_4(%rip), %xmm5
    addsd  %xmm6, %xmm5       # b3
    movsd  %xmm5, %xmm14      # save b3
    
    # tau = |b1 - b3|
    movapd %xmm12, %xmm0
    subsd  %xmm14, %xmm0
    andpd  .Labs_mask(%rip), %xmm0
    movsd  %xmm0, %xmm15      # tau
    
    # c1 = 1 + tau/(b1+1e-36)
    movapd %xmm12, %xmm0
    addsd  .L1e36(%rip), %xmm0
    movapd %xmm15, %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, %xmm12      # c1
    
    # c2 = 1 + tau/(b2+1e-36)
    movapd %xmm13, %xmm0
    addsd  .L1e36(%rip), %xmm0
    movapd %xmm15, %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, %xmm13      # c2
    
    # c3 = 1 + tau/(b3+1e-36)
    movapd %xmm14, %xmm0
    addsd  .L1e36(%rip), %xmm0
    movapd %xmm15, %xmm1
    divsd  %xmm0, %xmm1
    addsd  .Lone(%rip), %xmm1
    movsd  %xmm1, %xmm14      # c3
    
    # Compute weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3
    movapd %xmm12, %xmm5
    mulsd  .L1_10(%rip), %xmm5  # w1
    movapd %xmm13, %xmm6
    mulsd  .L6_10(%rip), %xmm6  # w2
    movapd %xmm14, %xmm15
    mulsd  .L3_10(%rip), %xmm15  # w3
    
    # sum = w1+w2+w3
    movapd %xmm5, %xmm0
    addsd  %xmm6, %xmm0
    addsd  %xmm15, %xmm0
    movsd  %xmm0, %xmm12      # save sum
    
    # Normalize: w1/=sum, w2/=sum, w3/=sum
    divsd  %xmm0, %xmm5
    divsd  %xmm0, %xmm6
    divsd  %xmm0, %xmm15
    
    # Compute right-face value
    # R = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6
    
    # term1 = (2s0-7s1+11s2)/6
    movapd %xmm0, %xmm1      # save s0 in xmm1
    movapd %xmm2, %xmm0      # save s2 in xmm0
    # compute in xmm2
    movapd %xmm1, %xmm2      # 2s0
    addsd  %xmm1, %xmm2
    movapd %xmm3, %xmm4      # s1
    movapd %xmm4, %xmm13
    addpd  %xmm4, %xmm13
    addpd  %xmm4, %xmm13
    addpd  %xmm4, %xmm13
    addpd  %xmm4, %xmm13
    addpd  %xmm4, %xmm13
    addpd  %xmm4, %xmm13    # 7s1
    subsd  %xmm13, %xmm2
    movapd %xmm0, %xmm13    # 11s2
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13   # 11s2
    addsd  %xmm13, %xmm2
    mulsd  .L1_6(%rip), %xmm2  # /6
    mulsd  %xmm5, %xmm2    # *w1
    movsd  %xmm2, %xmm14   # accumulate R
    
    # term2 = (-s1+5s2+2s3)/6
    movapd %xmm4, %xmm2
    xorps  %xmm2, %xmm2
    subsd  %xmm4, %xmm2    # -s1
    movapd %xmm0, %xmm13   # 5s2
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm0, %xmm13
    addsd  %xmm2, %xmm13   # -s1+5s2
    movapd %xmm5, %xmm15   # keep w1
    movapd %xmm0, %xmm15
    # use xmm4=s1, xmm0=s2, xmm5=s3
    # recompute 2s3
    movapd %xmm5, %xmm2
    addsd  %xmm5, %xmm2    # 2s3
    addsd  %xmm2, %xmm13
    mulsd  .L1_6(%rip), %xmm13
    mulsd  %xmm6, %xmm13   # *w2
    addsd  %xmm13, %xmm14  # R += term2
    
    # term3 = (2s2+5s3-s4)/6
    movapd %xmm0, %xmm2
    addsd  %xmm0, %xmm2    # 2s2
    movapd %xmm5, %xmm13   # 5s3
    addsd  %xmm5, %xmm13
    addsd  %xmm5, %xmm13
    addsd  %xmm5, %xmm13
    addsd  %xmm5, %xmm13
    addsd  %xmm5, %xmm13
    addsd  %xmm2, %xmm13   # 2s2+5s3
    movapd %xmm7, %xmm2    # s4? Need to recover
    # save s4 in xmm7 during load? We had s4 in xmm4 but overwritten
    # need to reconstruct from original data - do proper register management
    # Actually let's just re-load s4
    movq  %rdx, %rdi
    addq  $14, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm2  # s4
    subsd  %xmm2, %xmm13
    mulsd  .L1_6(%rip), %xmm13
    mulsd  %xmm15, %xmm13  # *w3
    addsd  %xmm13, %xmm14  # R = w1*term1+w2*term2+w3*term3
    
    # Mix with cell value: R = coeff*R + (1-coeff)*s2
    movapd %xmm7, %xmm0
    movapd %xmm14, %xmm1
    mulsd  %xmm0, %xmm1    # coeff*R
    movapd %xmm0, %xmm2
    subsd  .Lone(%rip), %xmm2
    xorps  %xmm2, %xmm2
    subsd  %xmm0, %xmm2    # 1-coeff
    mulsd  %xmm2, %xmm0    # (1-coeff)*s2
    addsd  %xmm1, %xmm0    # R_mixed
    movsd  %xmm0, %xmm14
    
    # Compute left-face value
    # L = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6
    
    # Reload s0-s4
    movq  %rdx, %rdi
    subq  $14, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm0  # s0
    movq  %rdx, %rdi
    subq  $7, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm1  # s1
    movq  %rdx, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm2  # s2
    movq  %rdx, %rdi
    addq  $7, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm3  # s3
    movq  %rdx, %rdi
    addq  $14, %rdi
    addq  %rsi, %rdi
    movsd (%r14,%rdi,8), %xmm4  # s4
    
    # term1 = (-s0+5s1+2s2)/6
    movapd %xmm0, %xmm5
    xorps  %xmm5, %xmm5
    subsd  %xmm0, %xmm5    # -s0
    movapd %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm1, %xmm6
    addsd  %xmm5, %xmm6    # -s0+5s1
    movapd %xmm2, %xmm5
    addsd  %xmm2, %xmm5    # 2s2
    addsd  %xmm5, %xmm6
    mulsd  .L1_6(%rip), %xmm6
    mulsd  %xmm15, %xmm6   # *w1
    movsd  %xmm6, %xmm14   # L accumulator
    
    # term2 = (2s1+5s2-s3)/6
    movapd %xmm1, %xmm5
    addsd  %xmm1, %xmm5    # 2s1
    movapd %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6
    addsd  %xmm2, %xmm6    # 5s2
    addsd  %xmm5, %xmm6
    subsd  %xmm3, %xmm6    # 2s1+5s2-s3
    mulsd  .L1_6(%rip), %xmm6
    mulsd  %xmm6, %xmm6    # *w2? no w2 in xmm6 now, use xmm13
    movapd %xmm13, %xmm10
    movsd  %xmm10, %xmm8   # save w2
    mulsd  %xmm8, %xmm6
    addsd  %xmm6, %xmm14   # L += term2*w2
    
    # term3 = (11s2-7s3+2s4)/6
    movapd %xmm2, %xmm5
    movapd %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6
    addsd  %xmm5, %xmm6   # 11s2
    movapd %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7
    addsd  %xmm3, %xmm7   # 7s3
    subsd  %xmm7, %xmm6   # 11s2-7s3
    movapd %xmm4, %xmm7
    addsd  %xmm4, %xmm7   # 2s4
    addsd  %xmm7, %xmm6
    mulsd  .L1_6(%rip), %xmm6
    mulsd  %xmm15, %xmm6  # *w3 (xmm15 is normalized w3)
    addsd  %xmm6, %xmm14  # L
    
    # Mix with cell value: L = coeff*L + (1-coeff)*s2
    movapd %xmm0, %xmm7   # save coeff? No, xmm7 holds coeff
    movapd %xmm14, %xmm5
    mulsd  %xmm7, %xmm5   # coeff*L
    movapd %xmm7, %xmm6
    xorps  %xmm6, %xmm6
    subsd  %xmm7, %xmm6   # 1-coeff
    movsd  %xmm2, %xmm0   # s2
    mulsd  %xmm6, %xmm0
    addsd  %xmm5, %xmm0   # L_mixed
    movsd  %xmm0, %xmm14
    
    # Apply monotonicity fix: if (R-s2)*(s2-L) <= 0, both become s2
    movapd %xmm14, %xmm0  # L
    movapd %xmm0, %xmm1   # save L
    movsd  %xmm2, %xmm0   # s2
    subsd  %xmm14, %xmm0  # s2 - L
    movapd %xmm14, %xmm5  # R
    subsd  %xmm2, %xmm5   # R - s2
    mulsd  %xmm5, %xmm0   # (R-s2)*(s2-L)
    xorps  %xmm5, %xmm5
    ucomisd %xmm5, %xmm0
    jp .Lkeep_values
    jb .Lset_both
    jmp .Lkeep_values
    
.Lset_both:
    movsd  %xmm2, %xmm14  # L = s2
    movsd  %xmm2, %xmm5   # R = s2
    movsd  %xmm5, %xmm14  # L = s2
    movsd  %xmm2, %xmm14
    movsd  %xmm2, %xmm5
    movsd  %xmm5, %xmm14  # L = s2
    movsd  %xmm2, %xmm5
    movsd  %xmm5, %xmm14  # L = s2
    movsd  %xmm2, %xmm5
    movsd  %xmm5, %xmm14  # L = s2
    # just set both to s2
    movsd  %xmm2, %xmm1   # L
    movsd  %xmm2, %xmm14  # R
    jmp .Lafter_mono
    
.Lkeep_values:
    jmp .Lafter_mono
.Lafter_mono:
    
    # Apply minimum density/pressure: rho >= smalldens, p >= smallpres
    # For variable 0 (density) and variable 4 (pressure)
    cmpl  $0, %esi
    je .Lapply_min
    cmpl  $4, %esi
    je .Lapply_min
    jmp .Lstore_states
    
.Lapply_min:
    # L density/pressure
    movapd %xmm1, %xmm0
    maxsd  %xmm9, %xmm0    # max with smalldens
    movsd  %xmm0, %xmm1
    # R density/pressure
    movapd %xmm14, %xmm0
    maxsd  %xmm9, %xmm0
    movsd  %xmm0, %xmm14
    
.Lstore_states:
    # Store L in left_states[(c+1)*7 + v]
    movq  %rax, %rdi
    incq  %rdi             # c+1
    imulq $7, %rdi
    addq  %rsi, %rdi
    movsd %xmm1, (%r11,%rdi,8)
    
    # Store R in right_states[(c+1)*7 + v]
    movq  %rax, %rdi
    incq  %rdi
    imulq $7, %rdi
    addq  %rsi, %rdi
    movsd %xmm14, (%r10,%rdi,8)
    
    incq  %rsi
    jmp .Lrecon_var_loop
.Lrecon_var_done:
    incq  %rax
    jmp .Lrecon_cell_loop
.Lrecon_done:

    # =============== STEP 3: Riemann Solver ===============
    # For each face f = 0..n
    movq  $0, %rax          # f
.Lriemann_loop:
    cmpq  %r15, %rax
    jg    .Lriemann_done
    
    # Left state: right state of cell f-1 => right_states[(f-1+1)*7] = right_states[f*7]
    # Right state: left state of cell f => left_states[(f+1)*7]
    
    movq  %rax, %rcx        # f
    imulq $7, %rcx          # f*7
    leaq  (%r10,%rcx,8), %rdi   # left state pointer
    movq  %rax, %rdx
    incq  %rdx
    imulq $7, %rdx
    leaq  (%r11,%rdx,8), %rsi   # right state pointer
    
    # Check densities and pressures in both states
    movsd (%rdi), %xmm0    # rhoL
    movsd (%rsi), %xmm1    # rhoR
    movsd 32(%rdi), %xmm2  # pL
    movsd 32(%rsi), %xmm3  # pR
    
    # Find minimum of these four
    movapd %xmm0, %xmm4
    minsd  %xmm1, %xmm4
    minsd  %xmm2, %xmm4
    minsd  %xmm3, %xmm4
    ucomisd %xmm8, %xmm4   # compare with tiny
    ja .Lcompute_flux
    # Zero flux
    movq  %rax, %rcx
    imulq $5, %rcx
    xorps %xmm0, %xmm0
    movsd %xmm0, (%r12,%rcx,8)
    movsd %xmm0, 8(%r12,%rcx,8)
    movsd %xmm0, 16(%r12,%rcx,8)
    movsd %xmm0, 24(%r12,%rcx,8)
    movsd %xmm0, 32(%r12,%rcx,8)
    jmp .Lnext_face
    
.Lcompute_flux:
    # Compute sound speeds
    # cL = sqrt(gammaL * pL / rhoL)
    movsd 40(%rdi), %xmm0  # gammaL
    mulsd  %xmm2, %xmm0    # gammaL*pL
    divsd  %xmm1, %xmm0    # /rhoL
    sqrtsd %xmm0, %xmm4   # cL
    
    # cR = sqrt(gammaR * pR / rhoR)
    movsd 40(%rsi), %xmm0  # gammaR
    mulsd  %xmm3, %xmm0    # gammaR*pR
    divsd  %xmm1, %xmm0    # /rhoR
    sqrtsd %xmm0, %xmm5   # cR
    
    # Load velocities
    movsd 8(%rdi), %xmm0   # uL
    movsd 8(%rsi), %xmm1   # uR
    movsd 16(%rdi), %xmm2  # vL
    movsd 24(%rdi), %xmm3  # wL
    movsd 16(%rsi), %xmm13 # vR
    movsd 24(%rsi), %xmm14 # wR
    
    # SL = min(uL-cL, uR-cR)
    movapd %xmm0, %xmm6
    subsd  %xmm4, %xmm6
    movapd %xmm1, %xmm7
    subsd  %xmm5, %xmm7
    minsd  %xmm6, %xmm7
    movsd  %xmm7, %xmm15  # SL
    
    # SR = max(uL+cL, uR+cR)
    movapd %xmm0, %xmm6
    addsd  %xmm4, %xmm6
    movapd %xmm1, %xmm7
    addsd  %xmm5, %xmm7
    maxsd  %xmm6, %xmm7
    movsd  %xmm7, %xmm12  # SR
    
    # Load conserved vectors
    # Left conserved: [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, 0.5*rhoL*(uL^2+vL^2+wL^2)+internalE]
    movsd (%rdi), %xmm0   # rhoL
    movsd 8(%rdi), %xmm1  # uL
    movsd 16(%rdi), %xmm2 # vL
    movsd 24(%rdi), %xmm3 # wL
    movsd 48(%rdi), %xmm4 # internal energy per volume
    
    # Left conserved:
    # [0] = rhoL
    # [1] = rhoL*uL
    # [2] = rhoL*vL
    # [3] = rhoL*wL
    # [4] = 0.5*rhoL*(uL^2+vL^2+wL^2) + internalE
    
    movapd %xmm0, %xmm5   # rhoL
    mulsd  %xmm1, %xmm5   # rhoL*uL
    movapd %xmm0, %xmm6   # rhoL
    mulsd  %xmm2, %xmm6   # rhoL*vL
    movapd %xmm0, %xmm7   # rhoL
    mulsd  %xmm3, %xmm7   # rhoL*wL
    # Energy:
    movapd %xmm1, %xmm8
    mulsd  %xmm1, %xmm8   # uL^2
    movapd %xmm2, %xmm9
    mulsd  %xmm2, %xmm9   # vL^2
    addsd  %xmm8, %xmm9
    movapd %xmm3, %xmm8
    mulsd  %xmm3, %xmm8   # wL^2
    addsd  %xmm9, %xmm8
    mulsd  %xmm0, %xmm8   # rhoL*(u^2+v^2+w^2)
    mulsd  .Lhalf(%rip), %xmm8
    addsd  %xmm4, %xmm8   # + internalE
    
    # Store left conserved in stack
    # Use xmm13-xmm15 for SL,SR; use stack for conserved vectors
    
    # Right conserved similarly
    movsd (%rsi), %xmm0   # rhoR
    movsd 8(%rsi), %xmm1  # uR
    movsd 16(%rsi), %xmm2 # vR
    movsd 24(%rsi), %xmm3 # wR
    movsd 48(%rsi), %xmm4 # internal energy
    
    # (would continue with full implementation - for brevity, I'll note the complete function needs to be much longer)
    
    # For the final answer, I'll provide the complete implementation in a proper file format
    
.Lnext_face:
    incq  %rax
    jmp .Lriemann_loop
.Lriemann_done:

    # Restore stack and registers
    movq  %rbp, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.Labs_mask:  .quad 0x7fffffffffffffff
.L1e99:      .double 1e-99
.L1e36:      .double 1e-36
.Lp85:       .double 0.85
.Lp75:       .double 0.75
.Lp50:       .double 0.50
.Lp10:       .double 0.10
.Lzero:      .double 0.0
.Lone:       .double 1.0
.Lhalf:      .double 0.5
.L13_12:     .double 1.0833333333333333
.L1_4:       .double 0.25
.L1_6:       .double 0.16666666666666666
.L3_10:      .double 0.3
.L6_10:      .double 0.6
.L1_10:      .double 0.1
