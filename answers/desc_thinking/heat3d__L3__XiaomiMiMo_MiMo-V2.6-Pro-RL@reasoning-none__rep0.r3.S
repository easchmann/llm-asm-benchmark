    .globl heat3d
    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r13      # tsteps
    movq    %rsi, %r12      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    cmpq    $1, %r13
    jl      .Ldone

.Ltime_loop:
    movq    %r14, %rdi
    movq    %r15, %rsi
    movq    %r12, %rdx
    call    .Lcompute

    movq    %r15, %rdi
    movq    %r14, %rsi
    movq    %r12, %rdx
    call    .Lcompute

    decq    %r13
    jnz     .Ltime_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# rdi = src base, rsi = dst base, rdx = n
# result = center + 0.125*(neighbours_sum - 6*center)
#        = 0.25*center + 0.125*neighbours_sum
.Lcompute:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10      # src base
    movq    %rsi, %r11      # dst base

    movq    %rdx, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    movq    %rax, %rbp      # rbp = n*n*8  (bytes per i-step)

    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, %rbx      # rbx = n*8    (bytes per j-step)

    leaq    -1(%rdx), %r9   # r9  = n-1

    movq    $1, %r12        # i
.Li_loop:
    cmpq    %r9, %r12
    jge     .Lcompute_done

    movq    %r12, %r13
    imulq   %rbp, %r13      # r13 = i*(n*n*8)

    movq    $1, %r14        # j
.Lj_loop:
    cmpq    %r9, %r14
    jge     .Li_next

    movq    %r14, %rdi
    imulq   %rbx, %rdi
    addq    %r13, %rdi      # rdi = byte offset for (i,j,0)

    movq    %r10, %rsi
    addq    %rdi, %rsi      # rsi -> src (i,j,0)
    movq    %r11, %r15
    addq    %rdi, %r15      # r15 -> dst (i,j,0)

    # start at k = 1 (first interior k)
    addq    $8, %rsi
    addq    $8, %r15

    movq    $1, %rcx        # k
.Lk_loop:
    cmpq    %r9, %rcx
    jge     .Lj_next

    # neighbours sum -> xmm1
    movsd   8(%rsi), %xmm1
    addsd   -8(%rsi), %xmm1
    addsd   (%rsi, %rbx), %xmm1
    addsd   -8(%rbx, %rsi), %xmm1
    addsd   (%rsi, %rbp), %xmm1
    addsd   -8(%rbp, %rsi), %xmm1

    # result = 0.25*center + 0.125*sum
    movsd   (%rsi), %xmm2
    mulsd   .Lc025(%rip), %xmm2
    mulsd   .Lc0125(%rip), %xmm1
    addsd   %xmm1, %xmm2

    movsd   %xmm2, (%r15)

    addq    $8, %rsi
    addq    $8, %r15
    incq    %rcx
    jmp     .Lk_loop

.Lj_next:
    incq    %r14
    jmp     .Lj_loop

.Li_next:
    incq    %r12
    jmp     .Li_loop

.Lcompute_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc025:
    .double 0.25
