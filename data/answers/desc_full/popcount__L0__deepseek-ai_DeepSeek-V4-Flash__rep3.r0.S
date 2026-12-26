.text
.globl popcount
popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    # We'll process 4 elements at a time using AVX2
    xor eax, eax                 # i = 0

.Lloop:
    cmp rdi, rax                 # i < n ?
    jle .Ldone

    # Check if we have at least 4 remaining
    mov rcx, rdi
    sub rcx, rax                 # remaining = n - i
    cmp rcx, 4
    jl  .Lscalar                 # handle tail with scalar code

    # Load 4 elements from a[i..i+3]
    vmovdqu ymm0, [rsi + rax*8]

    # Popcount per 64-bit lane
    vpopcntq ymm1, ymm0

    # Store to counts[i..i+3]
    vmovdqu [rdx + rax*8], ymm1

    add rax, 4
    jmp .Lloop

.Lscalar:
    # Process one element at a time
    mov r8, [rsi + rax*8]       # load a[i]
    xor ecx, ecx                # count = 0
.Lcount:
    test r8, r8
    jz  .Lstore
    lea r9, [r8 - 1]
    and r8, r9
    inc rcx
    jmp .Lcount
.Lstore:
    mov [rdx + rax*8], rcx      # counts[i] = count
    inc rax
    jmp .Lloop

.Ldone:
    ret
