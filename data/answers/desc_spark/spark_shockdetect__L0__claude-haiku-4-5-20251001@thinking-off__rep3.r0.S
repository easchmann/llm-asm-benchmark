.section .text
.globl spark_shockdetect

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny (double)
    # rcx = shock
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # Align stack to 16 bytes
    
    # r12 = n
    # r13 = q
    # xmm15 = tiny
    # rcx = shock
    mov %rdi, %r12
    mov %rsi, %r13
    movsd %xmm0, %xmm15
    
    # Loop counter i from 0 to n-1
    xor %r8, %r8          # i = 0
    
.Lloop_i:
    cmp %r8, %r12
    jle .Ldone
    
    # Initialize minp and minc to DBL_MAX
    movsd .Ldbmax(%rip), %xmm0  # minp = DBL_MAX
    movsd .Ldbmax(%rip), %xmm1  # minc = DBL_MAX
    
    # Inner loop: ii from i-1 to i+1
    mov %r8, %r9
    sub $1, %r9            # ii = i - 1
    
.Lloop_ii:
    cmp $1, %r9
    jg .Lend_inner_loop
    
    # Calculate offset for Q(ii, v) = q[7 * (ii + 1) + v]
    mov %r9, %r10
    add $1, %r10
    imul $56, %r10         # 7 * 8 = 56 bytes per cell
    add %r13, %r10         # r10 now points to cell ii
    
    # Load Q(ii, PRES) = Q(ii, 4)
    movsd 32(%r10), %xmm2  # 4 * 8 = 32
    
    # Compare and update minp
    comisd %xmm2, %xmm0
    jbe .Lminp_ok
    movsd %xmm2, %xmm0
.Lminp_ok:
    
    # Calculate sound speed: sqrt(gamma * pres / max(dens, tiny))
    movsd (%r10), %xmm3    # Q(ii, DENS)
    movsd 40(%r10), %xmm4  # Q(ii, GAMC)
    
    # Compare dens with tiny
    comisd %xmm15, %xmm3
    ja .Ldens_ok
    movsd %xmm15, %xmm3    # Use tiny if dens <= tiny
.Ldens_ok:
    
    # sound = sqrt(gamma * pres / dens)
    movsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5     # gamma * pres
    divsd %xmm3, %xmm5     # gamma * pres / dens
    sqrtsd %xmm5, %xmm5    # sqrt(...)
    
    # Compare and update minc
    comisd %xmm5, %xmm1
    jbe .Lminc_ok
    movsd %xmm5, %xmm1
.Lminc_ok:
    
    add $1, %r9
    jmp .Lloop_ii
    
.Lend_inner_loop:
    # Calculate divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    add %r13, %r9
    movsd 8(%r9), %xmm2   # Q(i+1, VELX)
    
    mov %r8, %r9
    add $1, %r9
    imul $56, %r9
    add %r13, %r9
    movsd 8(%r9), %xmm3   # Q(i-1, VELX)
    
    subsd %xmm3, %xmm2    # Q(i+1, VELX) - Q(i-1, VELX)
    mulsd .Lhalf(%rip), %xmm2  # 0.5 * (...)
    # divv in xmm2
    
    # Calculate gradp = 0.5 * |Q(i+1, PRES) - Q(i-1, PRES)|
    mov %r8, %r9
    add $2, %r9
    imul $56, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm3  # Q(i+1, PRES)
    
    mov %r8, %r9
    add $1, %r9
    imul $56, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm4  # Q(i-1, PRES)
    
    subsd %xmm4, %xmm3    # Q(i+1, PRES) - Q(i-1, PRES)
    mulsd .Lhalf(%rip), %xmm3  # 0.5 * (...)
    
    # gradp = abs(gradp)
    andpd .Labsmask(%rip), %xmm3
    # gradp in xmm3, divv in xmm2, minp in xmm0, minc in xmm1
    
    # Check: gradp >= 0.5 * minp
    movsd %xmm0, %xmm4
    mulsd .Lhalf(%rip), %xmm4    # 0.5 * minp
    comisd %xmm4, %xmm3
    jb .Lnot_shock        # gradp < 0.5 * minp
    
    # Check: -(0.1 * minc) >= divv
    movsd %xmm1, %xmm4
    mulsd .Lone_tenth(%rip), %xmm4   # 0.1 * minc
    xorpd %xmm5, %xmm5
    subsd %xmm4, %xmm5    # -(0.1 * minc)
    comisd %xmm2, %xmm5
    jb .Lnot_shock        # -(0.1 * minc) < divv
    
    # Both conditions met, shock[i] = 1
    mov $1, %rax
    mov %rax, (%rcx, %r8, 8)
    jmp .Lnext_i
    
.Lnot_shock:
    # shock[i] = 0
    mov $0, %rax
    mov %rax, (%rcx, %r8, 8)
    
.Lnext_i:
    add $1, %r8
    jmp .Lloop_i
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret

.section .rodata
.Ldbmax:    .quad 0x7fefffffffffffff
.Lhalf:     .double 0.5
.Lone_tenth: .double 0.1
.Labsmask:  .quad 0x7fffffffffffffff
