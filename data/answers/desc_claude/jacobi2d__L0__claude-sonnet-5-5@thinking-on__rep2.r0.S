    .text
    .globl jacobi2d
    .type jacobi2d, @function

.macro PASS src, dst
    lea  (\src,%r10), %r11        # current src row (i=1)
    lea  (\dst,%r10), %r12        # current dst row
    lea  (%r11,%r10), %r13        # row below
    lea  (%r11), %r14
    sub  %r10, %r14               # row above
    mov  $1, %r8                  # i
1:                                # row loop
    cmp  %r9, %r8
    jge  4f
    mov  $1, %rax                 # j
2:                                # vector loop
    lea  4(%rax), %rbx
    cmp  %r9, %rbx
    jg   3f
    vmovupd (%r11,%rax,8), %ymm0
    vaddpd -8(%r11,%rax,8), %ymm0, %ymm0
    vaddpd 8(%r11,%rax,8), %ymm0, %ymm0
    vaddpd (%r13,%rax,8), %ymm0, %ymm0
    vaddpd (%r14,%rax,8), %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)
    add  $4, %rax
    jmp  2b
3:                                # scalar loop
    cmp  %r9, %rax
    jge  5f
    vmovsd (%r11,%rax,8), %xmm0
    vaddsd -8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd 8(%r11,%rax,8), %xmm0, %xmm0
    vaddsd (%r13,%rax,8), %xmm0, %xmm0
    vaddsd (%r14,%rax,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%rax,8)
    inc  %rax
    jmp  3b
5:
    add  %r10, %r11
    add  %r10, %r12
    add  %r10, %r13
    add  %r10, %r14
    inc  %r8
    jmp  1b
4:
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    movabs $0x3FC999999999999A, %rax   # 0.2
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    lea  -1(%rsi), %r9            # n-1
    lea  (,%rsi,8), %r10          # row stride in bytes
.Ltloop:
    test %rdi, %rdi
    jle  .Ldone
    PASS %rdx, %rcx
    PASS %rcx, %rdx
    dec  %rdi
    jmp  .Ltloop
.Ldone:
    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
