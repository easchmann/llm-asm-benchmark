.intel_syntax noprefix
.text
.globl lower_bound
.type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 ABI arguments:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

lower_bound:
    push rbp
    mov  rbp, rsp
    push rbx
    mov  r9, rsp
    and  rsp, -32          # align stack to 32 bytes
    # keep the space for one aligned ymm spill slot
    sub  rsp, 32

    mov  r10, rcx          # r10 = keys
    mov  r11, r8           # r11 = idx
    mov  r9,  rdx          # r9  = q remaining
    mov  rbx, rdi          # rbx = n (callee-saved holder)

    test r9, r9
    jz   .done

.scalar_entry:
    test r9, r9
    jz   .done

.scalar:
    mov rax, [r10]         # rax = key
    mov r8, 0              # lo = 0
    mov rdi, rbx           # hi = n

.scalar_bs_loop:
    mov rdx, rdi
    sub rdx, r8            # rdx = len = hi - lo
    test rdx, rdx
    jz   .scalar_store

    mov rcx, rdx
    shr rcx, 5             # rcx = len >> 5
    test rcx, rcx
    mov  r12, 1
    cmovz rcx, r12         # rcx = max(len>>5, 1)

    lea r12, [r8 + rcx]    # probe = lo + step

    mov rdx, [rsi + r12*8] # rdx = sorted[probe]

    cmp rax, rdx
    jbe .scalar_left

    # key > sorted[probe] -> lo = probe+1
    lea r8, [r12 + 1]
    jmp .scalar_bs_loop

.scalar_left:
    # key <= sorted[probe] -> hi = probe
    mov rdi, r12
    jmp .scalar_bs_loop

.scalar_store:
    mov [r11], r8
    add r10, 8
    add r11, 8
    dec r9
    jnz .scalar

.done:
    mov rsp, r9
    pop rbx
    pop rbp
    ret

.section .note.GNU-stack,"",@progbits
