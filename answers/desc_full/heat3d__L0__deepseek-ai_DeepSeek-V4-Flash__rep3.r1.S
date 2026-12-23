    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp

    mov     %rsi, %rbp          # n
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B

    # Compute n*n
    mov     %rbp, %rax
    imul    %rbp, %rax          # n*n
    mov     %rax, %rbx          # plane stride in elements

    # Load constants
    vbroadcastsd    .LC0(%rip), %ymm8    # 0.125
    vbroadcastsd    .LC1(%rip), %ymm9    # -0.25

    xor     %r14, %r14          # t = 0
.Ltloop:
    cmp     %rdi, %r14
    jge     .Ldone_t

    # First loop: B from A
    mov     $1, %r15            # i
.Liloop1:
    cmp     %rbp, %r15
    jge     .Liloop1_end
    mov     $1, %rax            # j
.Ljloop1:
    cmp     %rbp, %rax
    jge     .Ljloop1_end
    # compute plane offset: i*n*n + j*n
    mov     %r15, %rdx
    imul    %rbx, %rdx          # i*n*n
    mov     %rax, %rcx
    imul    %rbp, %rcx          # j*n
    add     %rdx, %rcx          # total element offset for (i,j,0)
    # pointers:
    lea     (%r12,%rcx,8), %rsi   # A[i,j,0]
    lea     (%r13,%rcx,8), %rdi   # B[i,j,0]
    # Loop k from 1 to n-2
    mov     $1, %r8             # k
.Lkloop1:
    cmp     %rbp, %r8
    jge     .Lkloop1_end

    # Load A[i+1,j,k]
    mov     %r15, %rdx
    add     $1, %rdx
    imul    %rbx, %rdx
    add     %rcx, %rdx
    movsd   (%r12,%rdx,8), %xmm0
    # A[i-1,j,k]
    mov     %r15, %rdx
    sub     $1, %rdx
    imul    %rbx, %rdx
    add     %rcx, %rdx
    movsd   (%r12,%rdx,8), %xmm1
    # A[i,j,k]
    movsd   (%rsi,%r8,8), %xmm2
    # A[i,j+1,k]
    mov     %rax, %rdx
    add     $1, %rdx
    imul    %rbp, %rdx
    add     %r15, %rdx
    imul    %rbx, %rdx
    add     %r8, %rdx
    movsd   (%r12,%rdx,8), %xmm3
    # A[i,j-1,k]
    mov     %rax, %rdx
    sub     $1, %rdx
    imul    %rbp, %rdx
    add     %r15, %rdx
    imul    %rbx, %rdx
    add     %r8, %rdx
    movsd   (%r12,%rdx,8), %xmm4
    # A[i,j,k+1]
    mov     %r8, %rdx
    add     $1, %rdx
    movsd   (%rsi,%rdx,8), %xmm5
    # A[i,j,k-1]
    mov     %r8, %rdx
    sub     $1, %rdx
    movsd   (%rsi,%rdx,8), %xmm6

    # compute: B[i,j,k] = 0.125*( (A[i+1]-2*A[i]+A[i-1]) + (A[i,j+1]-2*A[i]+A[i,j-1]) + (A[i,j,k+1]-2*A[i]+A[i,j,k-1]) ) + A[i,j,k]
    # = 0.125*(A[i+1]+A[i-1]+A[i,j+1]+A[i,j-1]+A[i,j,k+1]+A[i,j,k-1] - 6*A[i]) + A[i]
    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7        # A[i+1]+A[i-1]
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    # Subtract 6*A[i]
    movsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10       # 2*A[i]
    addsd   %xmm2, %xmm10       # 3*A[i]
    addsd   %xmm2, %xmm10       # 4*A[i]
    addsd   %xmm2, %xmm10       # 5*A[i]
    addsd   %xmm2, %xmm10       # 6*A[i]
    subsd   %xmm10, %xmm7       # sum - 6*A[i]
    mulsd   .LC0(%rip), %xmm7   # *0.125
    addsd   %xmm2, %xmm7        # + A[i,j,k]
    movsd   %xmm7, (%rdi,%r8,8) # B[i,j,k]

    inc     %r8
    jmp     .Lkloop1
.Lkloop1_end:
    inc     %rax
    jmp     .Ljloop1
.Ljloop1_end:
    inc     %r15
    jmp     .Liloop1
.Liloop1_end:

    # Second loop: A from B (similar, swap A and B)
    mov     $1, %r15
.Liloop2:
    cmp     %rbp, %r15
    jge     .Liloop2_end
    mov     $1, %rax
.Ljloop2:
    cmp     %rbp, %rax
    jge     .Ljloop2_end
    mov     %r15, %rdx
    imul    %rbx, %rdx
    mov     %rax, %rcx
    imul    %rbp, %rcx
    add     %rdx, %rcx
    lea     (%r13,%rcx,8), %rsi   # B[i,j,0]
    lea     (%r12,%rcx,8), %rdi   # A[i,j,0]
    mov     $1, %r8
.Lkloop2:
    cmp     %rbp, %r8
    jge     .Lkloop2_end
    # Load from B:
    mov     %r15, %rdx
    add     $1, %rdx
    imul    %rbx, %rdx
    add     %rcx, %rdx
    movsd   (%r13,%rdx,8), %xmm0
    mov     %r15, %rdx
    sub     $1, %rdx
    imul    %rbx, %rdx
    add     %rcx, %rdx
    movsd   (%r13,%rdx,8), %xmm1
    movsd   (%rsi,%r8,8), %xmm2
    mov     %rax, %rdx
    add     $1, %rdx
    imul    %rbp, %rdx
    add     %r15, %rdx
    imul    %rbx, %rdx
    add     %r8, %rdx
    movsd   (%r13,%rdx,8), %xmm3
    mov     %rax, %rdx
    sub     $1, %rdx
    imul    %rbp, %rdx
    add     %r15, %rdx
    imul    %rbx, %rdx
    add     %r8, %rdx
    movsd   (%r13,%rdx,8), %xmm4
    mov     %r8, %rdx
    add     $1, %rdx
    movsd   (%rsi,%rdx,8), %xmm5
    mov     %r8, %rdx
    sub     $1, %rdx
    movsd   (%rsi,%rdx,8), %xmm6

    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    subsd   %xmm10, %xmm7
    mulsd   .LC0(%rip), %xmm7
    addsd   %xmm2, %xmm7
    movsd   %xmm7, (%rdi,%r8,8)

    inc     %r8
    jmp     .Lkloop2
.Lkloop2_end:
    inc     %rax
    jmp     .Ljloop2
.Ljloop2_end:
    inc     %r15
    jmp     .Liloop2
.Liloop2_end:

    inc     %r14
    jmp     .Ltloop

.Ldone_t:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
.LC0:   .double 0.125
.LC1:   .double -0.25
