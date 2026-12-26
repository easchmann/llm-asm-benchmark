.section .text
.globl lower_bound
.type lower_bound, @function
.p2align 4
lower_bound:
    # Save callee-saved registers
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Move arguments to callee-saved registers for safekeeping
    mov rbx, rdi        # n
    mov r12, rsi        # sorted
    mov r13, rdx        # q
    mov r14, rcx        # keys
    mov r15, r8         # idx

    # Check if q == 0 (though problem says q >= 1)
    test r13, r13
    jz .Ldone

.Lloop_key:
    # Load current key
    mov rdi, [r14]      # key = keys[t]
    add r14, 8          # advance keys pointer

    # Binary search: find first index i in [0, n] with sorted[i] >= key
    xor rax, rax        # low = 0
    mov rcx, rbx        # high = n

.Lbinsearch:
    cmp rax, rcx
    jge .Lbinsearch_done

    # mid = low + (high - low) / 2
    mov rdx, rcx
    sub rdx, rax
    shr rdx, 1
    add rdx, rax        # rdx = mid

    # Load sorted[mid]
    mov rsi, [r12 + rdx*8]

    # Compare sorted[mid] with key (signed comparison)
    cmp rsi, rdi
    jl .Lless           # if sorted[mid] < key

    # sorted[mid] >= key: move high to mid
    mov rcx, rdx
    jmp .Lbinsearch

.Lless:
    # sorted[mid] < key: move low to mid + 1
    lea rax, [rdx + 1]
    jmp .Lbinsearch

.Lbinsearch_done:
    # Store result (low) into idx
    mov [r15], rax
    add r15, 8          # advance idx pointer

    # Next key
    dec r13
    jnz .Lloop_key

.Ldone:
    # Restore callee-saved registers
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.size lower_bound, .-lower_bound
