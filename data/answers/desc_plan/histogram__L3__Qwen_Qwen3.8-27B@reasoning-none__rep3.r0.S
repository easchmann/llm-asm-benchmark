    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # System V ABI: caller-saved regs available: rax, rcx, rdx, rsi, rrdi, r8-r11
    # We'll use callee-saved if needed, but let's try to minimize saves.
    # We need: data pointer, hist pointer, counter.
    # rsi = data, rcx = hist (keep these, they are caller-saved but we're using them as base pointers)
    # Wait, rcx is caller-saved. We can use it since we don't need it for anything else.
    # rdi = n (counter)
    # r10 = data pointer (or use rsi directly and increment)
    # Let's use rsi for data, rcx for hist, rdi for counter.
    # We need a temp register for the loaded value. Use rax.

    mov r10, rsi          # r10 = data pointer (we'll advance this)
    # rcx = hist pointer
    # rdi = n

    test rdi, rdi
    jz .Ldone

.Lloop:
    mov rax, [r10]        # load data[i]
    add r10, 8            # advance data pointer
    inc [rcx + rax*8]     # hist[data[i]]++
    dec rdi
    jnz .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
