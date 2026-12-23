# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
        .section .rodata
        .align 8
.Lc_eighth:
        .double 0.125
.Lc_two:
        .double 2.0

        .text
        .globl heat3d
        .type heat3d, @function

# One sweep: dst[interior] = stencil(src)
# Register use inside the sweep:
#   r8  = row stride in bytes, r9 = plane stride in bytes
#   r10 = -plane stride, r11 = -row stride, rsi = n-2
#   r15/rbp = current src/dst plane start, rax/rbx = current element pointers
#   r12/r13/r14 = i/j/k loop counters
.macro SWEEP src, dst
        lea     (\src,%r9), %r15
        add     %r8, %r15
        add     $8, %r15
        lea     (\dst,%r9), %rbp
        add     %r8, %rbp
        add     $8, %rbp
        mov     %rsi, %r12
1:
        mov     %r15, %rax
        mov     %rbp, %rbx
        mov     %rsi, %r13
2:
        mov     %rsi, %r14
3:
        cmp     $4, %r14
        jb      4f
        vmovupd (%rax), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm1
        vmovupd (%rax,%r9), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rax,%r10), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%rax,%r8), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rax,%r11), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd 8(%rax), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  -8(%rax), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx)
        add     $32, %rax
        add     $32, %rbx
        sub     $4, %r14
        jmp     3b
4:
        test    %r14, %r14
        jz      5f
        vmovsd  (%rax), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm1
        vmovsd  (%rax,%r9), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rax,%r10), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%rax,%r8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rax,%r11), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  8(%rax), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  -8(%rax), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx)
        add     $8, %rax
        add     $8, %rbx
        dec     %r14
        jmp     4b
5:
        add     $16, %rax
        add     $16, %rbx
        dec     %r13
        jnz     2b
        add     %r9, %r15
        add     %r9, %rbp
        dec     %r12
        jnz     1b
.endm

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd .Lc_eighth(%rip), %ymm15
        vbroadcastsd .Lc_two(%rip), %ymm14

        lea     0(,%rsi,8), %r8         # row stride bytes = 8n
        mov     %r8, %r9
        imul    %rsi, %r9               # plane stride bytes = 8n^2
        mov     %r9, %r10
        neg     %r10
        mov     %r8, %r11
        neg     %r11
        sub     $2, %rsi                # interior count m = n-2

.Ltloop:
        SWEEP   %rdx, %rcx
        SWEEP   %rcx, %rdx
        dec     %rdi
        jnz     .Ltloop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
