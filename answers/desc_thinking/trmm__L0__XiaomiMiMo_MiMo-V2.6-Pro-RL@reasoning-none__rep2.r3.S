.globl trmm

.text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, rdx = B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0          # ymm0 = [alpha]*4

    leaq (,%rdi,8), %r14           # r14 = 8*m  (stride between A columns)
    leaq (,%rsi,8), %r15           # r15 = 8*n  (row stride for B)

    movq %rsi, %r8
    andq $-4, %r8                  # r8 = n & ~3
    movq %rsi, %r12
    subq %r8, %r12                 # r12 = n % 4

    xorq %r9, %r9                  # r9 = i
.Li:
    cmpq %rdi, %r9
    jge .Ldone

    leaq 1(%r9), %rbx              # rbx = k = i+1
    cmpq %rdi, %rbx
    jge .Lscale                    # no rows below i

    leaq 0(%rcx,%r9,8), %rcx       # rcx = &A[i+1][i]
    leaq 0(%rdx,%r9,8), %rdx       # rdx = &B[i][0]

.Lj4:
    leaq 0(%rdx,%r11,8), %rax      # rax = &B[i][j]
    vmovupd (%rax), %ymm1          # acc = B[i][j..]
    movq %rbx, %r13
.Lk4:
    cmpq %rdi, %r13
    jge .Lk4done
    vmovddup (%rcx), %xmm2         # broadcast A[k][i]
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vfmadd231pd (%r13,%r11,8), %ymm2, %ymm1   # WRONG: see fix below
    addq %r14, %rcx
    incq %r13
    jmp .Lk4

