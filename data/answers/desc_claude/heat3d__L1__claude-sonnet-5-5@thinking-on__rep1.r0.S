    .text
    .globl heat3d
    .type heat3d, @function

.macro BODY mv, mul, sub, add, r0, r1, r2, r3, c, two
    \mv   (%r10,%rax,8), \r0
    \mul  \two, \r0, \r1
    \mv   (%rbx,%rax,8), \r2
    \sub  \r1, \r2, \r2
    \add  (%rbp,%rax,8), \r2, \r2
    \mul  \c, \r2, \r2
    \add  \r2, \r0, \r3
    \mv   (%r8,%rax,8), \r2
    \sub  \r1, \r2, \r2
    \add  (%r9,%rax,8), \r2, \r2
    \mul  \c, \r2, \r2
    \add  \r2, \r3, \r3
    \mv   8(%r10,%rax,8), \r2
    \sub  \r1, \r2, \r2
    \add  -8(%r10,%rax,8), \r2, \r2
    \mul  \c, \r2, \r2
    \add  \r2, \r3, \r3
    \mv   \r3, (%r11,%rax,8)
.endm

.macro PASS src, dst
    lea   (\src,%r13), %r10
    add   %r12, %r10
    lea   (\dst,%r13), %r11
    add   %r12, %r11
    lea   -1(%r14), %r15
1:
    lea   -1(%r14), %rsi
2:
    lea   (%r10,%r13), %rbx
    mov   %r10, %rbp
    sub   %r13, %rbp
    lea   (%r10,%r12), %r8
    mov   %r10, %r9
    sub   %r12, %r9
    mov   $1, %eax
3:
    lea   3(%rax), %rdi
    cmp   %r14, %rdi
    jge   4f
    BODY  vmovupd, vmulpd, vsubpd, vaddpd, %ymm0, %ymm1, %ymm2, %ymm3, %ymm15, %ymm14
    add   $4, %rax
    jmp   3b
4:
    cmp   %r14, %rax
    jge   5f
    BODY  vmovsd, vmulsd, vsubsd, vaddsd, %xmm0, %xmm1, %xmm2, %xmm3, %xmm15, %xmm14
    inc   %rax
    jmp   4b
5:
    add   %r12, %r10
    add   %r12, %r11
    dec   %rsi
    jnz   2b
    lea   (%r10,%r12,2), %r10
    lea   (%r11,%r12,2), %r11
    dec   %r15
    jnz   1b
.endm

heat3d:
    push  %rbx
    push  %rbp
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    push  %rdi                 # tsteps at (%rsp)
    lea   -1(%rsi), %r14       # n-1
    lea   (,%rsi,8), %r12      # s1 bytes
    mov   %rsi, %r13
    imul  %r12, %r13           # s2 bytes
    movabs $0x3FC0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    movabs $0x4000000000000000, %rax
    vmovq %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14
6:
    PASS  %rdx, %rcx
    PASS  %rcx, %rdx
    subq  $1, (%rsp)
    jnz   6b
    vzeroupper
    pop   %rdi
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
