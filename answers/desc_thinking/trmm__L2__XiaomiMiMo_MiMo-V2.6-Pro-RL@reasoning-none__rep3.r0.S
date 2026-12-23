    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Arguments (SysV AMD64):
    # rdi: long m
    # rsi: long n
    # xmm0: double alpha
    # rdx: const double *A
    # rcx: double *B

    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Align stack to 16 bytes (pushed 5 registers (40 bytes) + 8 bytes return addr = 48 bytes)
    sub $8, %rsp

    # Save arguments
    mov %rdi, %r8           # r8 = m
    mov %rsi, %r9           # r9 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = B
    vmovsd %xmm0, (%rsp)    # Save alpha to stack

    # Save n in r8 (temporarily) to compute NC
    mov %n, %r8             # r8 = n
    mov $128, %rax          # Target block size
    xor %rdx, %rdx
    div %r8                 # rax = 128 / n
    cmp $2, %rax
    jge .Lcalc_nc
    mov $2, %rax            # min block cols = 2
.Lcalc_nc:
    cmp $16, %rax
    jle .Lnc_ok
    mov $16, %rax           # max block cols = 16
.Lnc_ok:
    mov %rax, %r10          # r10 = NC

    # Save m back to r8
    mov %rdi, %r8           # r8 = m
    mov %rsi, %r9           # r9 = n
    xor %r11, %r11          # r11 = jc (0)

.Louter:
    # Compute jc_end
    mov %r11, %rax
    add %r10, %rax
    cmp %r9, %rax
    jle .Ljc_end_ok
    mov %r9, %rax           # jc_end = n
.Ljc_end_ok:
    mov %rax, %r12          # r12 = jc_end

.Lmiddle:
    # Loop k = 0 to m-1
    xor %r13, %r13          # r13 = k (0)
    mov %r8, %rsi           # rsi = m
    cmp %r13, %rsi
    jle .Lmiddle_end

.Lk_loop:
    vmovsd (%rsp), %xmm0    # Load alpha -> xmm0
    vmovsd (%rsp), %xmm1    # Load alpha -> xmm1
    
    add %r15, %r13, %rdi    # Alignment check setup (nonsense, simple inside)
    
    # Compute row k of B
    imul %r9, %r13, %rax    # rax = k * n
    add %r11, %rax          # rax = k*n + jc
    lea (%r15, %rax, 8), %rdi  # rdi = &B[k][jc]

    # Compute reverse row j of B and col k of A
    mov %r12, %r11_j        # j starts at jc_end - 1
    dec %r11_j
.Lj_loop:
    cmp %r11, %r11_j
    jl .Lj_loop_end

    # Calculate &B[j][k]
    imul %r9, %r11_j, %rax  # rax = j * n
    add %r13, %rax          # rax = j*n + k
    lea (%r15, %rax, 8), %rdx  # rdx = &B[j][k]

    # Calculate &A[k][j]
    imul %r8, %r13, %rax    # rax = k * m
    add %r11_j, %rax        # rax = k*m + j
    lea (%r14, %rax, 8), %rsi  # rsi = &A[k][j]

    # Calculate &B[j][jc]
    imul %r9, %r11_j, %rax  # rax = j * n
    add %r11, %rax          # rax = j*n + jc
    lea (%r15, %rax, 8), %rcx  # rcx = &B[j][jc]

    # Length of strip = jc_end - jc
    mov %r12, %r8           # Temp move jc_end
    sub %r11, %r8           # r8 = Length (r8 was m, but we can reuse if careful, better wait)

    dec %r11_j
    jmp .Lj_loop

.Lj_loop_end:
.Lmiddle_end:
.Louter_end:
    add %r10, %r11          # jc += NC
    cmp %r9, %r11
    jl .Louter

    # Restore
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size trmm, .-trmm
