.code64
.text
.globl scal
.type scal, @function
scal:
    # System V ABI: n in rdi, a in xmm0, x in rsi

    # Save scalar a for tail handling
    movsd     %xmm0, %xmm1

    # Build YMM broadcast [a, a, a, a]
    vmovddup  %xmm0, %xmm2          # xmm2 = [a, a]
    vmovdqa   %xmm2, %ymm0          # ymm0 = [a, a, 0, 0]
    vmovddup  %ymm0, %ymm0          # ymm0 = [a, a, a, a]

    mov       %rdi, %rax            # rax = n
    and       $-4, %rdi             # rdi = (n/4)*4
    sub       %rdi, %rax            # rax = n % 4

    mov       %rdi, %rcx
    shr       $2, %rcx              # rcx = n/4

    # --- Main loop: 4 doubles per iteration ---
.Lmain:
    vmovupd   (%rsi), %ymm2
    vmulpd    %ymm0, %ymm2, %ymm2
    vmovupd   %ymm2, (%rsi)
    add       $32, %rsi
    dec       %rcx
    jnz       .Lmain

    # --- Tail: at most 3 remaining elements ---
    test      %rax, %rax
    je        .Ldone

    mov       %rax, %rdx
.Ltail:
    vmovsd    (%rsi), %xmm2
    vmulsd    %xmm1, %xmm2, %xmm2
    vmovsd    %xmm2, (%rsi)
    add       $8, %rsi
    dec       %rdx
    jnz       .Ltail

.Ldone:
    ret

.size scal, .-scal
