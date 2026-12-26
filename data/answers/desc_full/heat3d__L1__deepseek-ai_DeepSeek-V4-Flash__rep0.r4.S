    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp

    mov     %rdi, -8(%rsp)    # save tsteps
    mov     %rsi, %r15        # n
    mov     %rdx, %r12        # A
    mov     %rcx, %r13        # B

    movsd   .LC0(%rip), %xmm15

    mov     %r15, %rax
    imul    %r15, %rax
    mov     %rax, %r14        # n^2
    imul    %r15, %rax        # n^3

    lea     -2(%r15), %rbx    # n-2

    mov     -8(%rsp), %rdi    # tsteps
    xor     %ebp, %ebp        # tstep counter
.Ltstep:
    cmp     %rdi, %rbp
    jge     .Lend

    # Step 1: B from A
    xor     %r8, %r8          # i
.LiB:
    cmp     %rbx, %r8
    jge     .Lstep2
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rsi   # A[i]
    lea     -1(%r8), %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rdi   # A[i-1]
    lea     1(%r8), %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rdx   # A[i+1]
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rcx   # B[i]

    xor     %r9, %r9          # j
.LjB:
    cmp     %rbx, %r9
    jge     .Lnext_iB
    mov     %r9, %rax
    imul    %r15, %rax
    shl     $3, %rax

    lea     (%rsi,%rax), %r10   # A[i][j]
    lea     (%rdi,%rax), %r11   # A[i-1][j]
    lea     (%rdx,%rax), %r12   # A[i+1][j] (careful, overwrote r12 = A)
    lea     (%rcx,%rax), %r13   # B[i][j] (careful, overwrote r13 = B)

    # j-1 and j+1
    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r10,%rax), %rbp   # A[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r10,%rax), %r14   # A[i][j+1]

    xor     %rax, %rax        # k
.LkB:
    cmp     %rbx, %rax
    jge     .Lnext_jB
    mov     %rax, %rdx
    shl     $3, %rdx

    movsd   (%r10,%rdx), %xmm0    # A[i][j][k]
    movsd   (%r11,%rdx), %xmm1    # A[i-1][j][k]
    movsd   (%r12,%rdx), %xmm2    # A[i+1][j][k]

    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm4
    mulsd   %xmm15, %xmm4

    movsd   (%rbp,%rdx), %xmm5
    movsd   (%r14,%rdx), %xmm6

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm15, %xmm8

    movsd   8(%r10,%rdx), %xmm9
    movsd   -8(%r10,%rdx), %xmm10

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    mulsd   %xmm15, %xmm12

    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%r13,%rdx)

    inc     %rax
    jmp     .LkB
.Lnext_jB:
    inc     %r9
    jmp     .LjB
.Lnext_iB:
    inc     %r8
    jmp     .LiB

.Lstep2:
    # Step 2: A from B (similar, swap A and B)
    xor     %r8, %r8
.LiA:
    cmp     %rbx, %r8
    jge     .Ltstep_next
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rsi   # B[i]
    lea     -1(%r8), %rax
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rdi   # B[i-1]
    lea     1(%r8), %rax
    imul    %r14, %rax
    lea     (%r13,%rax,8), %rdx   # B[i+1]
    mov     %r8, %rax
    imul    %r14, %rax
    lea     (%r12,%rax,8), %rcx   # A[i]

    xor     %r9, %r9
.LjA:
    cmp     %rbx, %r9
    jge     .Lnext_iA
    mov     %r9, %rax
    imul    %r15, %rax
    shl     $3, %rax

    lea     (%rsi,%rax), %r10   # B[i][j]
    lea     (%rdi,%rax), %r11   # B[i-1][j]
    lea     (%rdx,%rax), %r12   # B[i+1][j]
    lea     (%rcx,%rax), %r13   # A[i][j]

    mov     %r9, %rax
    sub     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r10,%rax), %rbp   # B[i][j-1]

    mov     %r9, %rax
    add     $1, %rax
    imul    %r15, %rax
    shl     $3, %rax
    lea     (%r10,%rax), %r14   # B[i][j+1]

    xor     %rax, %rax
.LkA:
    cmp     %rbx, %rax
    jge     .Lnext_jA
    mov     %rax, %rdx
    shl     $3, %rdx

    movsd   (%r10,%rdx), %xmm0    # B[i][j][k]
    movsd   (%r11,%rdx), %xmm1    # B[i-1][j][k]
    movsd   (%r12,%rdx), %xmm2    # B[i+1][j][k]

    movsd   %xmm0, %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm2, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm1, %xmm4
    mulsd   %xmm15, %xmm4

    movsd   (%rbp,%rdx), %xmm5
    movsd   (%r14,%rdx), %xmm6

    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm7, %xmm8
    addsd   %xmm5, %xmm8
    mulsd   %xmm15, %xmm8

    movsd   8(%r10,%rdx), %xmm9
    movsd   -8(%r10,%rdx), %xmm10

    movsd   %xmm0, %xmm11
    addsd   %xmm0, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12
    addsd   %xmm10, %xmm12
    mulsd   %xmm15, %xmm12

    addsd   %xmm4, %xmm0
    addsd   %xmm8, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, (%r13,%rdx)

    inc     %rax
    jmp     .LkA
.Lnext_jA:
    inc     %r9
    jmp     .LjA
.Lnext_iA:
    inc     %r8
    jmp     .LiA

.Ltstep_next:
    inc     %rbp
    jmp     .Ltstep

.Lend:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.LC0:
    .double 0.125
    .size heat3d, .-heat3d
