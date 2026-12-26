    .text
    .globl scal
    .type scal, @function

scal:
    # Save callee-saved registers we use
    push %rbx
    push %rbp

    # Move pointer x into rbp, n into rbx
    mov %rsi, %rbp
    mov %rdi, %rbx

    # Broadcast scalar a (in xmm0) to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # If n < 4, go directly to scalar loop
    cmp $4, %rbx
    jl .Lscalar_only

    # Process full groups of 4 doubles
    mov %rbx, %rax          # rax = n
    shr $2, %rax            # rax = n / 4
    jz .Lscalar_only

    .align 16
.Lvec_loop:
    vmovupd (%rbp), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    add $32, %rbp
    dec %rax
    jnz .Lvec_loop

    # Handle remainder (n % 4)
    mov %rbx, %rax
    and $3, %rax
    jz .Ldone

.Lscalar_only:
    # rax already holds the remainder count for the scalar case
    # (when we jump here from the initial check, n might be < 4,
    #  so set rax = rbx in that case)
    cmp $4, %rbx
    jge .Lhave_remainder
    mov %rbx, %rax

.Lhave_remainder:
    test %rax, %rax
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rbp), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rbp)
    add $8, %rbp
    dec %rax
    jnz .Lscalar_loop

.Ldone:
    # Clear upper YMM state (optional but good practice)
    vzeroupper
    pop %rbp
    pop %rbx
    ret

    .size scal, .-scal
