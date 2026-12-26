.text
.globl ni_flattening
.type ni_flattening, @function

ni_flattening:
    # Arguments:
    #   rdi = n
    #   rsi = q
    #   rdx = flat

    # Save registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up loop counter
    xor %r8, %r8              # i = 0

    # Constants
    movsd .Lconst_1e99(%rip), %xmm14   # 1e-99
    movsd .Lconst_085(%rip), %xmm15    # 0.85
    movsd .Lconst_010(%rip), %xmm13    # 0.10
    movsd .Lconst_075(%rip), %xmm12    # 0.75
    movsd .Lconst_050(%rip), %xmm11    # 0.50
    movsd .Lconst_1(%rip), %xmm10      # 1.0
    movsd .Lconst_0(%rip), %xmm9       # 0.0

    # We need to go through all n elements
    test %rdi, %rdi
    jz .Lend

.Lloop:
    # Compute indices for cells i-2, i-1, i, i+1, i+2
    # Cell index in q: 7 * (i + 2)
    # So for offset d: 7 * (i + 2 + d)
    
    # Precompute the base offset in elements for cell i: 7*(i+2)
    lea (%r8,%r8,2), %rax       # 3*i (for later use in 7*i = 3*i + 4*i)
    lea (%r8,%rax,4), %rax      # i + 4*i = 5*i? no: let's just compute 7*i + 14
    
    # Actually we need: offset = 7*(i+2) = 7*i + 14
    # We can compute with multiplication by 7
    mov %r8, %rax
    imul $7, %rax
    add $14, %rax               # Base offset for cell i in q
    
    # Density for cell i: q[base + DENS] where DENS = 0
    # Pressure for cells: PRES = 4
    # Velocity X: VELX = 1
    
    # Compute dp = |Q(i+1,PRES) - Q(i-1,PRES)|
    movslq %eax, %rcx           # for current base (as 64-bit)
    
    # Q(i+1, PRES) = q[base+7 + 4] = q[base + 11]
    movsd (%rsi,%rcx,8), %xmm0  # q[base+4] -> PRES for cell i
    movsd 28(%rsi,%rcx,8), %xmm1 # q[base+11] -> PRES for cell i+1
    movsd -28(%rsi,%rcx,8), %xmm2 # q[base-3] -> PRES for cell i-1 (base-7+4)
    subsd %xmm2, %xmm1          # PRES(i+1) - PRES(i-1)
    movapd %xmm1, %xmm3
    andpd .Labs_mask(%rip), %xmm3  # absolute value
    movapd %xmm3, %xmm4         # dp
    
    # Compute dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|
    movsd 56(%rsi,%rcx,8), %xmm2 # q[base+14+4] -> PRES for i+2
    movsd -56(%rsi,%rcx,8), %xmm5 # q[base-14+4] -> PRES for i-2
    subsd %xmm5, %xmm2
    andpd .Labs_mask(%rip), %xmm2  # dp2 absolute
    
    # b = dp / max(dp2, 1e-99)
    movapd %xmm14, %xmm5        # 1e-99
    maxsd %xmm2, %xmm5          # max(dp2, 1e-99)
    divsd %xmm5, %xmm4          # b
    
    # z = dp / (Q(i,GAMC)*Q(i,PRES))
    movsd 48(%rsi,%rcx,8), %xmm5 # q[base+6] -> GAMC for cell i
    mulsd %xmm0, %xmm5          # gamma * PRES
    divsd %xmm5, %xmm3          # z = dp / (gamma*PRES)   (using absolute dp)
    
    # a = (0.85 - b) / 0.10
    movapd %xmm15, %xmm5        # 0.85
    subsd %xmm4, %xmm5          # 0.85 - b
    divsd %xmm13, %xmm5         # /0.10 -> a
    # clamp a to [0,1]
    minpd %xmm10, %xmm5         # a = min(a,1.0)
    maxpd %xmm9, %xmm5          # a = max(a,0.0)
    
    # f = 1.0
    movapd %xmm10, %xmm6        # f = 1.0
    
    # Check if Q(i+1,VELX) < Q(i,VELX)
    movsd 8(%rsi,%rcx,8), %xmm7  # q[base+1] -> VELX for i
    movsd 36(%rsi,%rcx,8), %xmm8 # q[base+9] -> VELX for i+1 (base+7+1)
    comisd %xmm7, %xmm8          # compare Q(i+1,VELX) vs Q(i,VELX)
    jae .Lskip_compression
    
    # Compute fz = (0.75 - z) / 0.50
    movapd %xmm12, %xmm0        # 0.75
    subsd %xmm3, %xmm0          # 0.75 - z
    divsd %xmm11, %xmm0         # fz
    minpd %xmm10, %xmm0         # clamp to 1.0
    # f = max(a, fz)
    maxpd %xmm5, %xmm0
    movapd %xmm0, %xmm6         # f = max(a, fz)
    
.Lskip_compression:
    # flat[i] = min(f, 1.0)
    minpd %xmm10, %xmm6
    movsd %xmm6, (%rdx,%r8,8)   # store to flat[i]
    
    # Increment i
    inc %r8
    cmp %rdi, %r8
    jl .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lconst_1e99:
    .double 1e-99
.Lconst_085:
    .double 0.85
.Lconst_010:
    .double 0.10
.Lconst_075:
    .double 0.75
.Lconst_050:
    .double 0.50
.Lconst_1:
    .double 1.0
.Lconst_0:
    .double 0.0

.size ni_flattening, .-ni_flattening
