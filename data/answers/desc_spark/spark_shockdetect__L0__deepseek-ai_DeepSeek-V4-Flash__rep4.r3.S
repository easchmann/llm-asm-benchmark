    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    # Arguments:
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = tiny (double)
    #   rdx = shock (long*)
    
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    movq %rdi, %r12       # n
    movq %rsi, %r13       # q
    movq %rdx, %r14       # shock
    movsd %xmm0, %xmm15   # tiny
    
    # Loop over i from 0 to n-1
    xorl %ebx, %ebx       # i = 0
.Lloop_i:
    cmpq %r12, %rbx
    jge .Lend_loop
    
    # Initialize minp = DBL_MAX, minc = DBL_MAX
    movabsq $0x7fefffffffffffff, %rax
    movq %rax, %xmm8      # minp
    movq %rax, %xmm9      # minc
    
    # Loop over ii = i-1 to i+1
    leaq -1(%rbx), %r10   # ii = i-1
    movq %rbx, %r11
    incq %r11             # i+1
.Lloop_ii:
    # Compute offset = 7*(ii+1)*8 = 56*(ii+1)
    leaq 1(%r10), %rax   # ii+1
    imulq $56, %rax, %rax
    leaq (%r13,%rax), %rcx # q + offset
    
    # Load density
    movsd (%rcx), %xmm1
    
    # r_eff = max(density, tiny)
    ucomisd %xmm15, %xmm1
    jbe .Luse_tiny
    movaps %xmm1, %xmm2
    jmp .Ldensity_ready
.Luse_tiny:
    movaps %xmm15, %xmm2
.Ldensity_ready:
    
    # Load pressure (offset 32) and gamma (offset 40)
    movsd 32(%rcx), %xmm3   # pressure
    movsd 40(%rcx), %xmm4   # gamma
    
    # Compute sound: sqrt(gamma * pressure / r_eff)
    mulsd %xmm3, %xmm4
    divsd %xmm2, %xmm4
    sqrtsd %xmm4, %xmm5
    
    # Update minc = min(minc, c)
    ucomisd %xmm5, %xmm9
    jbe .Lminc_keep
    movaps %xmm5, %xmm9
.Lminc_keep:
    
    # Update minp = min(minp, p)
    ucomisd %xmm3, %xmm8
    jbe .Lminp_keep
    movaps %xmm3, %xmm8
.Lminp_keep:
    
    incq %r10
    cmpq %r11, %r10
    jle .Lloop_ii
    
    # Compute divv = 0.5 * (Q(i+1,VELX) - Q(i-1,VELX))
    # Q(i+1,VELX) = q[7*(i+2)+1]
    leaq 2(%rbx), %rax    # i+2
    imulq $56, %rax, %rax
    movsd 8(%r13,%rax), %xmm6  # Q(i+1,VELX)
    
    # Q(i-1,VELX) = q[7*i+1]
    movq %rbx, %rax       # i
    imulq $56, %rax, %rax
    movsd 8(%r13,%rax), %xmm7  # Q(i-1,VELX)
    
    subsd %xmm7, %xmm6
    mulsd .Lhalf(%rip), %xmm6    # divv
    
    # Compute gradp = |0.5 * (Q(i+1,PRES) - Q(i-1,PRES))|
    leaq 2(%rbx), %rax    # i+2
    imulq $56, %rax, %rax
    movsd 32(%r13,%rax), %xmm10  # Q(i+1,PRES)
    
    movq %rbx, %rax       # i
    imulq $56, %rax, %rax
    movsd 32(%r13,%rax), %xmm11  # Q(i-1,PRES)
    
    subsd %xmm11, %xmm10
    mulsd .Lhalf(%rip), %xmm10
    # Absolute value: clear sign bit
    movq %xmm10, %rax
    btrq $63, %rax
    movq %rax, %xmm10
    
    # Check first condition: gradp >= 0.5 * minp
    movsd .Lhalf(%rip), %xmm12
    mulsd %xmm8, %xmm12
    ucomisd %xmm12, %xmm10
    jb .Lshock_false
    
    # Check second condition: -(0.1 * minc) >= divv
    movsd .Lpoint1(%rip), %xmm13
    mulsd %xmm9, %xmm13
    # negate
    xorps %xmm14, %xmm14
    subsd %xmm13, %xmm14
    ucomisd %xmm6, %xmm14
    jb .Lshock_false
    
    # Both true -> shock[i] = 1
    movq $1, (%r14,%rbx,8)
    jmp .Lnext_i
    
.Lshock_false:
    movq $0, (%r14,%rbx,8)
    
.Lnext_i:
    incq %rbx
    jmp .Lloop_i
    
.Lend_loop:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
.Lhalf: .double 0.5
.Lpoint1: .double 0.1
