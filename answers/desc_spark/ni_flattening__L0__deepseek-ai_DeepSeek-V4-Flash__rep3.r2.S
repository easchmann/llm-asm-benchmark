.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   rdx = flat (double*)
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Constants
    movsd   .LC1(%rip), %xmm14    # 1e-99
    movsd   .LC2(%rip), %xmm13    # 1.0
    movsd   .LC3(%rip), %xmm12    # 0.0
    movsd   .LC4(%rip), %xmm11    # 0.85
    movsd   .LC5(%rip), %xmm10    # 0.10
    movsd   .LC6(%rip), %xmm9     # 0.75
    movsd   .LC7(%rip), %xmm8     # 0.50
    
    # Prepare loop counter
    xor     %r8, %r8              # i = 0
    
    # Store base pointers for indexing
    mov     %rsi, %r15            # q base
    mov     %rdx, %r14            # flat base
    
    # Loop over i from 0 to n-1
.Lloop:
    cmp     %rdi, %r8
    jge     .Lend
    
    # Compute offset for Q(i, DENS) = q[7*(i+2) + 0]
    # offset in bytes = 7*(i+2)*8 = 56*(i+2)
    mov     %r8, %rax
    add     $2, %rax              # i+2
    imul    $56, %rax, %rax       # 56*(i+2)
    
    # Load neighbors for pressure differences
    # Q(i+1, PRES) - Q(i-1, PRES) : pressure field offset = 4*8 = 32 bytes
    # Q(i+1, PRES) offset = rax + 56 + 32 = rax + 88
    # Q(i-1, PRES) offset = rax - 56 + 32 = rax - 24
    movsd   88(%r15,%rax,1), %xmm0   # Q(i+1, PRES)
    movsd   -24(%r15,%rax,1), %xmm1  # Q(i-1, PRES)
    subsd   %xmm1, %xmm0             # dp = Q(i+1) - Q(i-1)
    movapd  %xmm0, %xmm2
    andpd   .LC8(%rip), %xmm2        # fabs(dp)
    
    # Q(i+2, PRES) - Q(i-2, PRES)
    # Q(i+2, PRES) offset = rax + 112 + 32 = rax + 144
    # Q(i-2, PRES) offset = rax - 112 + 32 = rax - 80
    movsd   144(%r15,%rax,1), %xmm0  # Q(i+2, PRES)
    movsd   -80(%r15,%rax,1), %xmm1  # Q(i-2, PRES)
    subsd   %xmm1, %xmm0             # dp2 = Q(i+2) - Q(i-2)
    movapd  %xmm0, %xmm3
    andpd   .LC8(%rip), %xmm3        # fabs(dp2)
    
    # dp2 = max(dp2, 1e-99)
    maxsd   %xmm14, %xmm3
    
    # b = dp / dp2
    divsd   %xmm3, %xmm2            # xmm2 = b
    
    # Compute z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Q(i, PRES) offset = rax + 32
    # Q(i, GAMC) offset = rax + 40
    movsd   32(%r15,%rax,1), %xmm0  # Q(i, PRES)
    movsd   40(%r15,%rax,1), %xmm1  # Q(i, GAMC)
    mulsd   %xmm1, %xmm0            # gamma * P
    
    # Need original dp (signed) for z
    movsd   88(%r15,%rax,1), %xmm1  # Q(i+1, PRES)
    movsd   -24(%r15,%rax,1), %xmm3 # Q(i-1, PRES)
    subsd   %xmm3, %xmm1            # dp signed
    divsd   %xmm0, %xmm1            # z = dp / (gamma*P)
    # xmm1 = z (signed)
    
    # a = (0.85 - b) / 0.10
    movapd  %xmm11, %xmm0
    subsd   %xmm2, %xmm0            # 0.85 - b
    divsd   %xmm10, %xmm0           # a
    # clamp a to [0,1]
    minpd   %xmm13, %xmm0
    maxpd   %xmm12, %xmm0
    
    # Check if Q(i+1, VELX) < Q(i, VELX)
    # Q(i+1, VELX) offset = rax + 56 + 8 = rax + 64
    # Q(i, VELX) offset = rax + 8
    movsd   64(%r15,%rax,1), %xmm2  # Q(i+1, VELX)
    movsd   8(%r15,%rax,1), %xmm3   # Q(i, VELX)
    ucomisd %xmm3, %xmm2
    jae     .Lskip_vel
    
    # Compute fz = (0.75 - z) / 0.50
    movapd  %xmm9, %xmm1
    subsd   %xmm1, %xmm1            # (0.75 - z) but we need z in xmm1
    # fix: we have z in xmm1, so:
    movapd  %xmm1, %xmm3            # save z
    movapd  %xmm9, %xmm1
    subsd   %xmm3, %xmm1            # 0.75 - z
    divsd   %xmm8, %xmm1            # fz
    minpd   %xmm13, %xmm1           # min(fz, 1.0)
    
    # f = max(a, fz)
    maxpd   %xmm1, %xmm0
    
.Lskip_vel:
    # flat[i] = min(f, 1.0)
    minpd   %xmm13, %xmm0
    mov     %r8, %rax
    shl     $3, %rax                # i * 8
    movsd   %xmm0, (%r14,%rax,1)
    
    inc     %r8
    jmp     .Lloop
    
.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.LC1: .double 1e-99
.align 8
.LC2: .double 1.0
.align 8
.LC3: .double 0.0
.align 8
.LC4: .double 0.85
.align 8
.LC5: .double 0.10
.align 8
.LC6: .double 0.75
.align 8
.LC7: .double 0.50
.align 8
.LC8: .quad 0x7FFFFFFFFFFFFFFF   # mask for fabs
.size ni_flattening, .-ni_flattening
