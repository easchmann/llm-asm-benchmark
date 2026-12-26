.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.Lthree3:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree1:
    .double 3.0

.text
jacobi1d:
    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (half-steps)
    shl $1, rdi

    # r8 = 1 + ((n - 2) & -4)
    mov rsi, rax
    sub $2, rax
    and $-4, rax
    lea (1, rax), r8

    # r9 = n - 1
    mov rsi, r9
    sub $1, r9

    # ymm2 = broadcast 3.0
    vmovapd .Lthree3(%rip), ymm2

    jz .Ldone

.Lhalfstep_loop:
    # Vector part
    mov $1, rax
    cmp rax, r8
    jge .Lscalar_start

.Lvec_loop:
    # r10 = 8 * rax
    mov rax, r10
    shl $3, r10

    # Load src[i-1..i+2] from rdx + 8*i - 8
    # Load src[i..i+3]   from rdx + 8*i
    # Load src[i+1..i+4] from rdx + 8*i + 8
    vmovupd (rdx, r10, -8), ymm0    # src[i-1..i+2]
    vmovupd (rdx, r10), ymm1        # src[i..i+3]
    vmovupd (rdx, r10, 8), ymm3     # src[i+1..i+4]

    vaddpd ymm1, ymm0, ymm0
    vaddpd ymm3, ymm0, ymm0
    vdivpd ymm2, ymm0, ymm0

    vmovupd ymm0, (rcx, r10)        # store to dst + 8*i

    add $4, rax
    cmp rax, r8
    jl .Lvec_loop

.Lscalar_start:
    # rax is now >= 1, proceed to scalar if rax < r9
    cmp rax, r9
    jge .Lswap

.Lscalar_loop:
    mov rax, r10
    shl $3, r10                      # r10 = 8*i

    vmovsd (rdx, r10, -8), xmm0     # src[i-1]
    vmovsd (rdx, r10), xmm1         # src[i]
    vmovsd (rdx, r10, 8), xmm3      # src[i+1]

    vaddsd xmm1, xmm0, xmm0
    vaddsd xmm3, xmm0, xmm0
    vdivsd .Lthree1(%rip), xmm0

    vmovsd xmm0, (rcx, r10)

    add $1, rax
    cmp rax, r9
    jl .Lscalar_loop

.Lswap:
    xchg rdx, rcx
    dec rdi
    jnz .Lhalfstep_loop

.Ldone:
    vzeroupper
    ret
