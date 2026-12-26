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
    # Store all incoming arguments to their own registers immediately
    mov  r9,    rdi        # r9  = n
    mov  r10,   rsi        # r10 = sorted
    mov  r11,   rdx        # r11 = q
    mov  rax,   rcx        # rax = keys
    mov  rcx,   r8         # rcx = idx

    test r11, r11
    jz   .done

    push rbx

.scalar_loop:
    mov  r8,  [rax]        # r8 = key

    xor  rsi, rsi          # lo = 0
    mov  rdi, r9           # hi = n

.bs_loop:
    mov  rdx, rdi
    sub  rdx, rsi          # len = hi - lo
    test rdx, rdx
    jz   .store

    mov  rbx, rdx
    shr  rbx, 5            # step = len >> 5
    test rbx, rbx
    mov  rdx, 1
    cmovz rbx, rdx         # step = max(len>>5, 1)

    lea  rsi, [rsi + rbx]  # lo = lo + step

    cmp  r8, [r10 + rsi*8] # compare key with sorted[lo]
    jae  .bs_loop          # key >= sorted[probe] -> lo = probe+1 already done
    # key < sorted[probe] -> hi = probe
    mov  rdi, rsi
    jmp .bs_loop

.store:
    mov  [rcx], rdi        # idx = hi
    add  rax, 8
    add  rcx, 8
    dec  r11
    jnz  .scalar_loop

    pop  rbx

.done:
    ret

.section .note.GNU-stack,"",@progbits
