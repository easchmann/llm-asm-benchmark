    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist array
    xor eax, eax
    mov r8, rcx                # save hist base
    mov r9, rdx                # save nbins
    lea r10, [rcx + rdx*8]     # end pointer
.Lzero:
    cmp rcx, r10
    jae .Lzero_done
    mov [rcx], rax
    add rcx, 8
    jmp .Lzero
.Lzero_done:
    mov rcx, r8                # restore hist base

    # Now process data
    mov rax, rdi               # n
    test rax, rax
    jz .Ldone

    # Scalar loop for simplicity and correctness
.Lloop:
    mov r8, [rsi]              # value
    inc qword ptr [rcx + r8*8]
    add rsi, 8
    dec rax
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
