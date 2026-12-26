.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Prologue: save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp          # align stack to 16 bytes after pushes

    mov %rdi, %r12        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # B

    # n-2 is the max interior index
    lea -2(%r13), %rbx    # rbx = n-2 (last interior index)

    # Load 3.0 once
    movsd .Lthree(%rip), %xmm5

    # Outer loop over tsteps
    xor %r10d, %r10d      # t = 0
.Ltloop:
    cmp %r12, %r10
    jge .Ldone

    # Compute B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %rax          # i = 1

.Lb_scalar:
    cmp %rbx, %rax
    jg .Lb_done
    lea -1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm0    # A[i-1]
    movsd (%r14,%rax,8), %xmm1    # A[i]
    lea 1(%rax), %rcx
    movsd (%r14,%rcx,8), %xmm2    # A[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%r15,%rax,8)    # B[i]
    inc %rax
    jmp .Lb_scalar
.Lb_done:

    # Compute A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %rax          # i = 1

.La_scalar:
    cmp %rbx, %rax
    jg .La_done
    lea -1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm0    # B[i-1]
    movsd (%r15,%rax,8), %xmm1    # B[i]
    lea 1(%rax), %rcx
    movsd (%r15,%rcx,8), %xmm2    # B[i+1]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, (%r14,%rax,8)    # A[i]
    inc %rax
    jmp .La_scalar
.La_done:

    inc %r10
    jmp .Ltloop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.Lthree:
    .double 3.0
