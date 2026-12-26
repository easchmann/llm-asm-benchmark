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
    
    # Compute offsets for q indices
    # index = 7 * (i + 2) + field
    # For i+2: offset = 7*(i+2) bytes
    mov     %r8, %rax
    add     $2, %rax              # i+2
    imul    $7, %rax, %rax
    shl     $3, %rax              # multiply by 8 (double size)
    
    # Load neighbors for pressure differences
    # Q(i+1, PRES) - Q(i-1, PRES)
    mov     %rax, %rbx
    sub     $56, %rbx             # 7*8 = 56 bytes for 1 cell
    movsd   (%r15,%rbx,1), %xmm0  # Q(i-1, PRES)
    mov     %rax, %rcx
    add     $56, %rcx             # offset for i+1
    movsd   (%r15,%rcx,1), %xmm1  # Q(i+1, PRES)
    subsd   %xmm0, %xmm1          # dp = Q(i+1) - Q(i-1)
    movapd  %xmm1, %xmm2
    andpd   .LC8(%rip), %xmm2     # fabs(dp)
    
    # Q(i+2, PRES) - Q(i-2, PRES)
    mov     %rax, %rbx
    sub     $112, %rbx            # 14*8 = 112 bytes for 2 cells
    movsd   (%r15,%rbx,1), %xmm0  # Q(i-2, PRES)
    mov     %rax, %rcx
    add     $112, %rcx            # offset for i+2
    movsd   (%r15,%rcx,1), %xmm1  # Q(i+2, PRES)
    subsd   %xmm0, %xmm1          # dp2 = Q(i+2) - Q(i-2)
    movapd  %xmm1, %xmm3
    andpd   .LC8(%rip), %xmm3     # fabs(dp2)
    
    # dp2 = max(dp2, 1e-99)
    maxsd   %xmm14, %xmm3
    
    # b = dp / dp2
    divsd   %xmm3, %xmm2          # xmm2 = b
    
    # Compute z = dp / (Q(i, GAMC) * Q(i, PRES))
    # Q(i, GAMC) = q[7*(i+2) + 5]
    # Q(i, PRES) = q[7*(i+2) + 4]
    mov     %rax, %rcx            # offset for Q(i, ...)
    movsd   (%r15,%rcx,1), %xmm0  # Q(i, PRES) offset = 4
    # Actually need to add specific offsets:
    # Q(i, DENS)=offset 0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
    # Q(i, PRES) offset = 7*(i+2)*8 + 4*8 = rax + 32
    # Q(i, GAMC) offset = 7*(i+2)*8 + 5*8 = rax + 40
    lea    32(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm0         # Q(i, PRES)
    lea    40(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm1         # Q(i, GAMC)
    mulsd   %xmm1, %xmm0          # Q(i, GAMC) * Q(i, PRES)
    divsd   %xmm0, %xmm1          # wait, need dp / (gamma*P)
    # Actually: z = dp / (Q(i, GAMC) * Q(i, PRES))
    # We have dp in xmm1 originally (but we overwrote it), let's recompute
    # Better: recompute dp
    mov     %rax, %rbx
    sub     $56, %rbx
    movsd   (%r15,%rbx,1), %xmm0
    mov     %rax, %rcx
    add     $56, %rcx
    movsd   (%r15,%rcx,1), %xmm1
    subsd   %xmm0, %xmm1          # dp
    # Now compute gamma*P
    lea    32(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm0         # PRES
    lea    40(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm3         # GAMC
    mulsd   %xmm3, %xmm0
    divsd   %xmm0, %xmm1          # z = dp / (gamma*P)
    
    # a = (0.85 - b) / 0.10
    movapd  %xmm11, %xmm0
    subsd   %xmm2, %xmm0          # 0.85 - b
    divsd   %xmm10, %xmm0         # a
    # clamp a to [0,1]
    minpd   %xmm13, %xmm0
    maxpd   %xmm12, %xmm0
    
    # Check if Q(i+1, VELX) < Q(i, VELX)
    # Q(i+1, VELX) offset = rax + 56 + 8 = rax + 64
    # Q(i, VELX) offset = rax + 8
    lea    64(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm2         # Q(i+1, VELX)
    lea    8(%r15,%rax,1), %rbx
    movsd   (%rbx), %xmm3         # Q(i, VELX)
    ucomisd %xmm3, %xmm2
    jae     .Lskip_vel
    
    # Compute fz = (0.75 - z) / 0.50
    movapd  %xmm9, %xmm2
    subsd   %xmm1, %xmm2          # 0.75 - z
    divsd   %xmm8, %xmm2          # fz
    minpd   %xmm13, %xmm2         # min(fz, 1.0)
    
    # f = max(a, fz)
    maxpd   %xmm2, %xmm0
    
.Lskip_vel:
    # flat[i] = min(f, 1.0)
    minpd   %xmm13, %xmm0
    mov     %r8, %rax
    shl     $3, %rax              # i * 8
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
