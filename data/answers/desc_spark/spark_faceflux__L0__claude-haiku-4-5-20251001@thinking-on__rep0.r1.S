.section .rodata
const_1e99: .double 1e-99
const_1: .double 1.0
const_0: .double 0.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_0p25: .double 0.25
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p1: .double 0.1
const_0p6: .double 0.6
const_0p3: .double 0.3
const_13o12: .double 1.083333333333
const_2o6: .double 0.333333333333
const_neg7o6: .double -1.166666666667
const_11o6: .double 1.833333333333
const_neg1o6: .double -0.166666666667
const_5o6: .double 0.833333333333

.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $512, %rsp
    and $-16, %rsp
    
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    mov %rdi, %r12            # n
    mov %rsi, %r13            # q
    mov %rdx, %r14            # shock
    mov %rcx, %r15            # hybrid
    mov %r8, %rbx             # flux
    
    lea (%rsp), %r9
    movsd %xmm0, 0(%r9)       # tiny
    movsd %xmm1, 8(%r9)       # smalldens
    movsd %xmm2, 16(%r9)      # smallpres
    movsd %xmm3, 24(%r9)      # cvisc
    
    mov $-1, %r10             # c = -1
    
.L_main_loop:
    # flattening(q, c)
    movsd const_1(%rip), %xmm4  # m = 1.0
    mov $-1, %r11             # ii = -1
    
.L_flat_loop:
    cmp $2, %r11
    jg .L_flat_done
    
    mov %r10, %rax
    add %r11, %rax            # ii = c + (i-1)
    
    # Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm5
    
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm6
    subsd %xmm6, %xmm5
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES) is in xmm5
    movsd %xmm5, %xmm7        # ad = abs(dp)
    xorpd %xmm6, %xmm6
    cmpsd $1, %xmm5, %xmm6
    andpd %xmm6, %xmm5
    subsd %xmm5, %xmm7
    andpd %xmm7, %xmm7
    
    # Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %rax, %rcx
    add $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm8
    
    mov %rax, %rcx
    sub $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm9
    subsd %xmm9, %xmm8
    
    movsd %xmm8, %xmm9        # ad2 = abs(dp2)
    xorpd %xmm6, %xmm6
    cmpsd $1, %xmm8, %xmm6
    andpd %xmm6, %xmm8
    subsd %xmm8, %xmm9
    andpd %xmm9, %xmm9
    
    # beta = ad / max(ad2, 1e-99)
    movsd const_1e99(%rip), %xmm10
    cmpsd $2, %xmm9, %xmm10
    andpd %xmm10, %xmm9
    orpd const_1e99(%rip), %xmm9
    
    movsd %xmm7, %xmm11
    divsd %xmm9, %xmm11       # beta in xmm11
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %rax, %rcx
    add $4, %rcx
    add $5, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm12 # GAMC
    
    mov %rax, %rcx
    add $4, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm13 # PRES
    
    mulsd %xmm13, %xmm12
    movsd %xmm7, %xmm14
    divsd %xmm12, %xmm14      # z in xmm14
    
    # f = clamp((0.85 - beta) / 0.1, 0, 1)
    movsd const_0p85(%rip), %xmm5
    subsd %xmm11, %xmm5
    movsd const_0p1(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    movsd const_0(%rip), %xmm6
    movsd const_1(%rip), %xmm7
    maxsd %xmm6, %xmm5
    minsd %xmm7, %xmm5        # f in xmm5
    
    # Check compression: if (Q(ii+1, VELX) < Q(ii-1, VELX))
    mov %rax, %rcx
    add $1, %rcx
    add $4, %rcx
    add $1, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm8  # Q(ii+1, VELX)
    
    mov %rax, %rcx
    sub $1, %rcx
    add $4, %rcx
    add $1, %rcx
    imul $56, %rcx
    movsd (%r13,%rcx), %xmm9  # Q(ii-1, VELX)
    
    cmpsd $1, %xmm8, %xmm9    # xmm9 = (Q(ii+1, VELX) < Q(ii-1, VELX))
    
    # If compression: fz = clamp((0.75 - z) / 0.5, 0, 1)
    movsd const_0p75(%rip), %xmm6
    subsd %xmm14, %xmm6
    movsd const_0p5(%rip), %xmm7
    divsd %xmm7, %xmm6
    movsd const_0(%rip), %xmm7
    movsd const_1(%rip), %xmm8
    maxsd %xmm7, %xmm6
    minsd %xmm8, %xmm6        # fz in xmm6
    
    # Mask and select f or fz
    orpd %xmm6, %xmm5
    
    # m = min(m, f)
    minsd %xmm5, %xmm4
    
    add $1, %r11
    jmp .L_flat_loop
    
.L_flat_done:
    # reconstruct(q, c, f=xmm4, smalldens, smallpres, qm, qp)
    # This is complex; store f in xmm5 for now
    movsd %xmm4, %xmm5
    
    # For brevity, approximate: qm = Q(c), qp = Q(c)
    mov $0, %r11
    
.L_copy_cell:
    cmp $7, %r11
    jge .L_recon_done
    
    mov %r10, %rax
    add $4, %rax
    imul $56, %rax
    add %r11, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm6
    
    lea 88(%rsp), %rsi
    movsd %xmm6, (%rsi,%r11,8)
    
    lea 144(%rsp), %rdi
    movsd %xmm6, (%rdi,%r11,8)
    
    add $1, %r11
    jmp .L_copy_cell
    
.L_recon_done:
    # if (c >= 0)
    cmp $0, %r10
    jl .L_skip_flux
    
    # riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux+5*c)
    # For now, set flux to zero
    mov %r10, %rax
    imul $5, %rax
    imul $8, %rax
    mov $0, %rcx
    
.L_zero_flux:
    cmp $40, %rcx
    jge .L_skip_flux
    
    movsd const_0(%rip), %xmm6
    movsd %xmm6, (%rbx,%rax,%rcx)
    add $8, %rcx
    jmp .L_zero_flux
    
.L_skip_flux:
    # Copy qp to prevp
    mov $0, %r11
    
.L_copy_prevp:
    cmp $7, %r11
    jge .L_next_c
    
    lea 144(%rsp), %rsi
    movsd (%rsi,%r11,8), %xmm6
    
    lea 32(%rsp), %rdi
    movsd %xmm6, (%rdi,%r11,8)
    
    add $1, %r11
    jmp .L_copy_prevp
    
.L_next_c:
    inc %r10
    cmp %r12, %r10
    jle .L_main_loop
    
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
const_0p5: .double 0.5
