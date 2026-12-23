    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    // rdi = n, rsi = q, rdx = flat
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r15          // r15 = n
    movq %rsi, %r12          // r12 = q
    movq %rdx, %r13          // r13 = flat
    
    // Load constants
    movsd .LC0(%rip), %xmm14   // 1e-99
    movsd .LC1(%rip), %xmm13   // 0.85
    movsd .LC2(%rip), %xmm12   // 0.75
    movsd .LC4(%rip), %xmm10   // 1.0
    movsd .LC5(%rip), %xmm8    // 0.1
    movsd .LC6(%rip), %xmm9    // 0.5
    movsd .LC8(%rip), %xmm7    // 0.0
    movdqa .LC7(%rip), %xmm11  // 0x7FFFFFFFFFFFFFFF (abs mask)
    
    xorl %ebx, %ebx           // i = 0

.Lloop_i:
    cmpq %r15, %rbx
    jge .Ldone
    
    movsd %xmm10, %xmm15       // m = 1.0

    // Process j = i-1, i, i+1
    
    // ---- j = i-1 ----
    movq %r12, %rax
    movq %rbx, %rdx
    imulq $56, %rdx
    addq %rdx, %rax           // rax = q + 56*i
    
    // p[j-2] = p[i-3] at offset 56*i+32
    // p[j+2] = p[i+1] at offset 56*i+256
    movsd 32(%rax), %xmm0     // p[i-3]
    movsd 256(%rax), %xmm1    // p[i+1]
    subsd %xmm0, %xmm1
    andpd %xmm11, %xmm1       // |p[j+2]-p[j-2]| = d2
    
    // p[j-1] = p[i-2] at offset 56*i+88
    // p[j+1] = p[i] at offset 56*i+200
    movsd 88(%rax), %xmm0     // p[i-2]
    movsd 200(%rax), %xmm2    // p[i]
    subsd %xmm0, %xmm2
    andpd %xmm11, %xmm2       // |p[j+1]-p[j-1]| = d1
    
    maxsd %xmm14, %xmm1       // max(d2, 1e-99)
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0        // beta = d1/max(d2,1e-99)
    
    movsd 144(%rax), %xmm3    // p[j] = p[i-1] at 56*i+144
    movsd 152(%rax), %xmm4    // gamma[j] = gamma[i-1] at 56*i+152
    mulsd %xmm3, %xmm4        // gamma[j]*p[j]
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5        // z = d1/(gamma[j]*p[j])
    
    // f = max(0, min(1, (0.85 - beta)/0.1))
    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6        // 0.85 - beta
    divsd %xmm8, %xmm6        // /0.1
    maxsd %xmm7, %xmm6        // max(0,...)
    minsd %xmm10, %xmm6       // min(1,...)
    
    // Check u[j+1] < u[j-1]
    movsd 64(%rax), %xmm0     // u[j-1] = u[i-2] at 56*i+64
    movsd 176(%rax), %xmm1    // u[j+1] = u[i] at 56*i+176
    comisd %xmm0, %xmm1
    jb .Luj1_less
    movsd %xmm10, %xmm6       // f = 1
    jmp .Lapply_j1
    
.Luj1_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0        // 0.75 - z
    divsd %xmm9, %xmm0        // /0.5
    maxsd %xmm7, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6
    
.Lapply_j1:
    minsd %xmm6, %xmm15       // m = min(m, f)
    
    // ---- j = i ----
    // p[j-2] = p[i-2] at offset 56*i+88
    // p[j+2] = p[i+2] at offset 56*i+312
    // p[j-1] = p[i-1] at offset 56*i+144
    // p[j+1] = p[i+1] at offset 56*i+256
    // p[j]   = p[i] at offset 56*i+200
    // gamma[j]=gamma[i] at offset 56*i+208
    // u[j-1] = u[i-1] at offset 56*i+120
    // u[j+1] = u[i+1] at offset 56*i+232
    
    movsd 88(%rax), %xmm0     // p[i-2]
    movsd 312(%rax), %xmm1    // p[i+2]
    subsd %xmm0, %xmm1
    andpd %xmm11, %xmm1
    
    movsd 144(%rax), %xmm0    // p[i-1]
    movsd 256(%rax), %xmm2    // p[i+1]
    subsd %xmm0, %xmm2
    andpd %xmm11, %xmm2
    
    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0        // beta
    
    movsd 200(%rax), %xmm3    // p[i] at 56*i+200
    movsd 208(%rax), %xmm4    // gamma[i] at 56*i+208
    mulsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5        // z
    
    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm7, %xmm6
    minsd %xmm10, %xmm6
    
    movsd 120(%rax), %xmm0    // u[i-1] at 56*i+120
    movsd 232(%rax), %xmm1    // u[i+1] at 56*i+232
    comisd %xmm0, %xmm1
    jb .Luj2_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j2
    
.Luj2_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm7, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6
    
.Lapply_j2:
    minsd %xmm6, %xmm15
    
    // ---- j = i+1 ----
    // p[j-2] = p[i-1] at offset 56*i+144
    // p[j+2] = p[i+3] at offset 56*i+368
    // p[j-1] = p[i] at offset 56*i+200
    // p[j+1] = p[i+2] at offset 56*i+312
    // p[j]   = p[i+1] at offset 56*i+256
    // gamma[j]=gamma[i+1] at offset 56*i+264
    // u[j-1] = u[i] at offset 56*i+176
    // u[j+1] = u[i+2] at offset 56*i+288
    
    movsd 144(%rax), %xmm0    // p[i-1]
    movsd 368(%rax), %xmm1    // p[i+3]
    subsd %xmm0, %xmm1
    andpd %xmm11, %xmm1
    
    movsd 200(%rax), %xmm0    // p[i]
    movsd 312(%rax), %xmm2    // p[i+2]
    subsd %xmm0, %xmm2
    andpd %xmm11, %xmm2
    
    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0        // beta
    
    movsd 256(%rax), %xmm3    // p[i+1] at 56*i+256
    movsd 264(%rax), %xmm4    // gamma[i+1] at 56*i+264
    mulsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5        // z
    
    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm7, %xmm6
    minsd %xmm10, %xmm6
    
    movsd 176(%rax), %xmm0    // u[i] at 56*i+176
    movsd 288(%rax), %xmm1    // u[i+2] at 56*i+288
    comisd %xmm0, %xmm1
    jb .Luj3_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j3
    
.Luj3_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm7, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6
    
.Lapply_j3:
    minsd %xmm6, %xmm15
    
    movsd %xmm15, (%r13,%rbx,8)
    
    incq %rbx
    jmp .Lloop_i
    
.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.LC0: .double 1e-99
.LC1: .double 0.85
.LC2: .double 0.75
.LC4: .double 1.0
.LC5: .double 0.1
.LC6: .double 0.5
.LC7: .quad 0x7FFFFFFFFFFFFFFF
.LC8: .double 0.0
