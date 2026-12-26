    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq    %r9, %r9              # i = 0
    movq    %rsi, %r8             # row pointer
    leaq    (,%rdi,8), %r11       # row stride in bytes
.Lrow:
    cmpq    %rdi, %r9
    jge     .Ldone
    xorpd   %xmm0, %xmm0          # acc vector 0
    xorpd   %xmm1, %xmm1          # acc vector 1
    xorpd   %xmm2, %xmm2          # scalar acc
    leaq    1(%r9), %r10          # count = i+1
    xorq    %rax, %rax            # j = 0
.Lvec4:
    leaq    4(%rax), %r10
    cmpq    %r9, %r10             # j+4 <= i+1  <=>  j+4-1 <= i  <=> j+3 < i+1
    jg      .Lvec2chk
    movupd  (%r8,%rax,8), %xmm3
    movupd  16(%r8,%rax,8), %xmm4
    movupd  (%rdx,%rax,8), %xmm5
    movupd  16(%rdx,%rax,8), %xmm6
    mulpd   %xmm5, %xmm3
    mulpd   %xmm6, %xmm4
    addpd   %xmm3, %xmm0
    addpd   %xmm4, %xmm1
    addq    $4, %rax
    jmp     .Lvec4
.Lvec2chk:
    # remaining elements: j..i inclusive
.Ltail:
    cmpq    %r9, %rax
    jg      .Lreduce
    movsd   (%r8,%rax,8), %xmm3
    mulsd   (%rdx,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    jmp     .Ltail
.Lreduce:
    addpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm3
    unpckhpd %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    addq    %r11, %r8
    incq    %r9
    jmp     .Lrow
.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
