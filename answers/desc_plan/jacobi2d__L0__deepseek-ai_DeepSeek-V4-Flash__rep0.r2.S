.globl jacobi2d

.text

.align 8
const_0p2:
    .double 0.2

# Function: void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp

    mov %rdi, %rbx          # tsteps
    mov %rsi, %r12          # n (original value)
    mov %rdx, %r13          # A base
    mov %rcx, %r14          # B base

    # store n
    mov %rsi, 8(%rsp)

    # if tsteps <= 0, done
    test %rbx, %rbx
    jle .Ldone_outer

    # compute row stride = n * 8
    shl $3, %r12            # r12 = n * 8

    # load 0.2 constant
    movsd const_0p2(%rip), %xmm7
    vbroadcastsd %xmm7, %ymm6

    # interior width = n - 2
    mov 8(%rsp), %rax
    sub $2, %rax
    mov %rax, 0(%rsp)       # store interior width

.Louter_loop:

    # Phase 1: B = compute from A
    mov $1, %r8             # i = 1

    # if n <= 3, skip phase 1 (no interior rows)
    mov 8(%rsp), %rax
    cmp $3, %rax
    jle .Lphase2_start

.Lrow_loop_phase1:
    # compute row offset = i * stride
    mov %r8, %rax
    imul %r12, %rax         # rax = i * stride

    # r9 = A + (i-1)*stride
    mov %r13, %r9
    mov %rax, %rcx
    sub %r12, %rcx
    add %rcx, %r9

    # r10 = A + i*stride
    mov %r13, %r10
    add %rax, %r10

    # r11 = A + (i+1)*stride
    mov %r13, %r11
    add %rax, %r11
    add %r12, %r11

    # rdi = B + i*stride
    mov %r14, %rdi
    add %rax, %rdi

    # vector loop start column j = 1
    mov $1, %rsi

    # interior width in rax
    mov 0(%rsp), %rax
    cmp $4, %rax
    jl .Lscalar_start_phase1

    # max j for vector = width - 3
    mov 0(%rsp), %rax
    sub $3, %rax

.Lvector_loop_phase1:
    vmovupd (%r9,%rsi,8), %ymm0
    vmovupd -8(%r10,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmovupd 8(%r10,%rsi,8), %ymm3
    vmovupd (%r11,%rsi,8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%rsi,8)

    add $4, %rsi
    cmp %rax, %rsi
    jle .Lvector_loop_phase1

    # now handle remainder (j = rsi .. n-2 inclusive)
    # bound for scalar: j <= n-2, i.e., j < n-1
    mov 8(%rsp), %rax
    sub $1, %rax            # n-1 (exclusive bound)
    jmp .Lscalar_check_phase1

.Lscalar_start_phase1:
    # no vector, j starts at 1
    mov 8(%rsp), %rax
    sub $1, %rax

.Lscalar_check_phase1:
    cmp %rax, %rsi
    jge .Lrow_done_phase1

.Lscalar_loop_phase1:
    movsd (%r9,%rsi,8), %xmm0
    addsd (%r10,%rsi,8), %xmm0
    addsd -8(%r10,%rsi,8), %xmm0
    addsd 8(%r10,%rsi,8), %xmm0
    addsd (%r11,%rsi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    inc %rsi
    cmp %rax, %rsi
    jl .Lscalar_loop_phase1

.Lrow_done_phase1:
    inc %r8
    mov 8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jl .Lrow_loop_phase1

.Lphase2_start:
    # Phase 2: A = compute from B
    mov $1, %r8

    mov 8(%rsp), %rax
    cmp $3, %rax
    jle .Louter_done

.Lrow_loop_phase2:
    mov %r8, %rax
    imul %r12, %rax

    # r9 = B + (i-1)*stride
    mov %r14, %r9
    mov %rax, %rcx
    sub %r12, %rcx
    add %rcx, %r9

    # r10 = B + i*stride
    mov %r14, %r10
    add %rax, %r10

    # r11 = B + (i+1)*stride
    mov %r14, %r11
    add %rax, %r11
    add %r12, %r11

    # rdi = A + i*stride
    mov %r13, %rdi
    add %rax, %rdi

    mov $1, %rsi

    mov 0(%rsp), %rax
    cmp $4, %rax
    jl .Lscalar_start_phase2

    mov 0(%rsp), %rax
    sub $3, %rax

.Lvector_loop_phase2:
    vmovupd (%r9,%rsi,8), %ymm0
    vmovupd -8(%r10,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmovupd 8(%r10,%rsi,8), %ymm3
    vmovupd (%r11,%rsi,8), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0

    vmovupd %ymm0, (%rdi,%rsi,8)

    add $4, %rsi
    cmp %rax, %rsi
    jle .Lvector_loop_phase2

    mov 8(%rsp), %rax
    sub $1, %rax
    jmp .Lscalar_check_phase2

.Lscalar_start_phase2:
    mov 8(%rsp), %rax
    sub $1, %rax

.Lscalar_check_phase2:
    cmp %rax, %rsi
    jge .Lrow_done_phase2

.Lscalar_loop_phase2:
    movsd (%r9,%rsi,8), %xmm0
    addsd (%r10,%rsi,8), %xmm0
    addsd -8(%r10,%rsi,8), %xmm0
    addsd 8(%r10,%rsi,8), %xmm0
    addsd (%r11,%rsi,8), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rdi,%rsi,8)

    inc %rsi
    cmp %rax, %rsi
    jl .Lscalar_loop_phase2

.Lrow_done_phase2:
    inc %r8
    mov 8(%rsp), %rax
    sub $1, %rax
    cmp %rax, %r8
    jl .Lrow_loop_phase2

.Louter_done:
    dec %rbx
    test %rbx, %rbx
    jg .Louter_loop

.Ldone_outer:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
