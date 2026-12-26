.text
.globl trmv
.type trmv,@function
trmv:
    xorq %r8, %r8              # i = 0
    movq %rsi, %r9             # row pointer
    testq %rdi, %rdi
    jle .Ldone
.Lrow:
    xorpd %xmm0, %xmm0         # vector accumulator
    xorpd %xmm1, %xmm1         # scalar accumulator
    leaq 1(%r8), %r11          # len = i+1
    xorq %r10, %r10            # j = 0
    movq %r11, %rax
    andq $-4, %rax             # vector limit (multiple of 4)
    jz .Ltail
.Lvec:
    movupd (%r9,%r10,8), %xmm2
    movupd (%rdx,%r10,8), %xmm3
    mulpd %xmm3, %xmm2
    addpd %xmm2, %xmm0
    movupd 16(%r9,%r10,8), %xmm4
    movupd 16(%rdx,%r10,8), %xmm5
    mulpd %xmm5, %xmm4
    addpd %xmm4, %xmm1
    addq $4, %r10
    cmpq %rax, %r10
    jb .Lvec
.Ltail:
    addpd %xmm1, %xmm0         # merge the two vector accumulators
    xorpd %xmm1, %xmm1
    cmpq %r11, %r10
    jae .Lreduce
.Ltl:
    movsd (%r9,%r10,8), %xmm2
    mulsd (%rdx,%r10,8), %xmm2
    addsd %xmm2, %xmm1
    incq %r10
    cmpq %r11, %r10
    jb .Ltl
.Lreduce:
    movapd %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    leaq (%r9,%rdi,8), %r9     # next row
    incq %r8
    cmpq %rdi, %r8
    jb .Lrow
.Ldone:
    ret
.size trmv,.-trmv
.section .note.GNU-stack,"",@progbits
