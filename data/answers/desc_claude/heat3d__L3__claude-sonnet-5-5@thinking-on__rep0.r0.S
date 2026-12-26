        .text
        .globl heat3d
        .type heat3d, @function

# rsi = n-1 (k limit), rbx = row bytes, r13 = plane bytes,
# r12 = -row, rbp = -plane, xmm7 = 0.125
.macro STEP src, dst
        mov     %r13, %r14              # i offset (i=1)
        lea     -1(%rsi), %r15          # i count = n-2
1:
        lea     (%r14,%rbx), %rax       # j=1 offset
        lea     -1(%rsi), %rdi          # j count = n-2
2:
        lea     (\src,%rax), %r9
        lea     (\dst,%rax), %r11
        mov     $1, %r10d
3:
        lea     (%r9,%r10,8), %r8
        movsd   (%r8), %xmm1
        movapd  %xmm1, %xmm2
        addsd   %xmm2, %xmm2
        movsd   (%r8,%r13), %xmm0
        addsd   (%r8,%rbp), %xmm0
        subsd   %xmm2, %xmm0
        mulsd   %xmm7, %xmm0
        movsd   (%r8,%rbx), %xmm3
        addsd   (%r8,%r12), %xmm3
        subsd   %xmm2, %xmm3
        mulsd   %xmm7, %xmm3
        movsd   -8(%r8), %xmm4
        addsd   8(%r8), %xmm4
        subsd   %xmm2, %xmm4
        mulsd   %xmm7, %xmm4
        addsd   %xmm0, %xmm1
        addsd   %xmm3, %xmm1
        addsd   %xmm4, %xmm1
        movsd   %xmm1, (%r11,%r10,8)
        inc     %r10
        cmp     %rsi, %r10
        jb      3b
        add     %rbx, %rax
        dec     %rdi
        jnz     2b
        add     %r13, %r14
        dec     %r15
        jnz     1b
.endm

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp
        mov     %rdi, (%rsp)            # tsteps
        mov     %rsi, %rbx
        shl     $3, %rbx                # row bytes
        mov     %rbx, %r13
        imul    %rsi, %r13              # plane bytes
        mov     %rbx, %r12
        neg     %r12
        mov     %r13, %rbp
        neg     %rbp
        mov     $0x3FC0000000000000, %rax
        movq    %rax, %xmm7             # 0.125
        dec     %rsi                    # rsi = n-1
.Lt:
        STEP    %rdx, %rcx              # A -> B
        STEP    %rcx, %rdx              # B -> A
        decq    (%rsp)
        jnz     .Lt
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
