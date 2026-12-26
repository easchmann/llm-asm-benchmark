    .text
    .globl cg
    .type cg, @function

# local matvec: rsi = src, rdi = dst, uses rbx=nx, rbp=ny, r12=nz
.Lmv:
    mov     $6, %eax
    cvtsi2sd %rax, %xmm7
    mov     %rbp, %rcx
    imul    %r12, %rcx              # rcx = ny*nz
    xor     %r11d, %r11d
    xor     %r8d, %r8d
.Lmv_i:
    xor     %r9d, %r9d
.Lmv_j:
    xor     %r10d, %r10d
.Lmv_k:
    movsd   (%rsi,%r11,8), %xmm0
    mulsd   %xmm7, %xmm0
    test    %r10, %r10
    jz      1f
    subsd   -8(%rsi,%r11,8), %xmm0
1:  lea     1(%r10), %rax
    cmp     %r12, %rax
    jae     2f
    subsd   8(%rsi,%r11,8), %xmm0
2:  test    %r9, %r9
    jz      3f
    mov     %r11, %rax
    sub     %r12, %rax
    subsd   (%rsi,%rax,8), %xmm0
3:  lea     1(%r9), %rax
    cmp     %rbp, %rax
    jae     4f
    lea     (%r11,%r12), %rax
    subsd   (%rsi,%rax,8), %xmm0
4:  test    %r8, %r8
    jz      5f
    mov     %r11, %rax
    sub     %rcx, %rax
    subsd   (%rsi,%rax,8), %xmm0
5:  lea     1(%r8), %rax
    cmp     %rbx, %rax
    jae     6f
    lea     (%r11,%rcx), %rax
    subsd   (%rsi,%rax,8), %xmm0
6:  movsd   %xmm0, (%rdi,%r11,8)
    inc     %r11
    inc     %r10
    cmp     %r12, %r10
    jb      .Lmv_k
    inc     %r9
    cmp     %rbp, %r9
    jb      .Lmv_j
    inc     %r8
    cmp     %rbx, %r8
    jb      .Lmv_i
    ret

# local dot: rsi, rdi pointers, rcx = n (>=1); result xmm0
.Ldot:
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
1:  movsd   (%rsi,%rax,8), %xmm1
    mulsd   (%rdi,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    cmp     %rcx, %rax
    jb      1b
    ret

cg:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     56(%rsp), %r13          # work
    sub     $48, %rsp
    mov     %rdi, %rbx
    mov     %rsi, %rbp
    mov     %rdx, %r12
    mov     %r9, 0(%rsp)            # x
    mov     %r8, 8(%rsp)            # b
    mov     %rcx, 16(%rsp)          # iters
    mov     %rbx, %rax
    imul    %rbp, %rax
    imul    %r12, %rax
    mov     %rax, 24(%rsp)          # n
    lea     (%r13,%rax,8), %r14     # p
    lea     (%r14,%rax,8), %r15     # Ap
    mov     0(%rsp), %rsi
    mov     %r15, %rdi
    call    .Lmv
    mov     8(%rsp), %r8
    mov     24(%rsp), %rcx
    xor     %eax, %eax
1:  movsd   (%r8,%rax,8), %xmm0
    subsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    movsd   %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      1b
    mov     %r13, %rsi
    mov     %r13, %rdi
    mov     24(%rsp), %rcx
    call    .Ldot
    movsd   %xmm0, 32(%rsp)

.Liter:
    cmpq    $0, 16(%rsp)
    je      .Ldone
    movsd   32(%rsp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne     1f
    jp      1f
    jmp     .Ldone
1:  mov     %r14, %rsi
    mov     %r15, %rdi
    call    .Lmv
    mov     %r14, %rsi
    mov     %r15, %rdi
    mov     24(%rsp), %rcx
    call    .Ldot
    movsd   32(%rsp), %xmm3
    divsd   %xmm0, %xmm3            # alpha = rr / pAp
    mov     0(%rsp), %rsi
    mov     24(%rsp), %rcx
    xorpd   %xmm4, %xmm4
    xor     %eax, %eax
2:  movsd   (%r14,%rax,8), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   (%rsi,%rax,8), %xmm1
    movsd   %xmm1, (%rsi,%rax,8)
    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%r13,%rax,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13,%rax,8)
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm4
    inc     %rax
    cmp     %rcx, %rax
    jb      2b
    movsd   %xmm4, %xmm5
    divsd   32(%rsp), %xmm5         # beta
    movsd   %xmm4, 32(%rsp)
    xor     %eax, %eax
3:  movsd   (%r14,%rax,8), %xmm1
    mulsd   %xmm5, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r14,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jb      3b
    decq    16(%rsp)
    jmp     .Liter

.Ldone:
    movsd   32(%rsp), %xmm0
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
