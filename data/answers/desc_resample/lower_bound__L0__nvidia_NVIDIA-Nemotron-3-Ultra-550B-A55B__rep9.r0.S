.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push rbx
    push r12
    mov r9, rdx        # q
    xor r10, r10       # t = 0
.loop_keys:
    cmp r10, r9
    jge .done
    mov r11, [rcx + r10*8]   # key = keys[t]
    xor rdx, rdx             # lo = 0
    mov r12, rdi             # hi = n
.loop_bs:
    cmp rdx, r12
    jge .bs_done
    mov rax, r12
    sub rax, rdx
    shr rax, 1
    add rax, rdx             # mid = lo + (hi - lo) / 2
    mov rbx, [rsi + rax*8]   # sorted[mid]
    cmp rbx, r11
    jl .less
    # else hi = mid
    mov r12, rax
    jmp .loop_bs
.less:
    lea rdx, [rax + 1]       # lo = mid + 1
    jmp .loop_bs
.bs_done:
    mov [r8 + r10*8], rdx    # idx[t] = lo
    inc r10
    jmp .loop_keys
.done:
    pop r12
    pop rbx
    ret
.size lower_bound, .-lower_bound
